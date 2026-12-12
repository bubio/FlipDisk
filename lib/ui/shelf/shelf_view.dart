import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../library_model.dart';
import '../../models/game.dart';
import '../../models/library_data.dart';
import '../../services/search.dart';
import '../common/mac_controls.dart';
import '../common/mac_menu.dart';
import '../detail/game_detail_view.dart';
import '../dialogs/error_dialog.dart';
import '../dialogs/game_dialog.dart';
import 'game_case.dart';

/// 1 枚あたりのめくり時間（仕様書 §5.2）。
const _flipDurationPerCard = Duration(milliseconds: 150);
const _flipDurationMax = Duration(milliseconds: 900);

/// Cover Flow 型の棚（仕様書 §5.1）。中央に選択中ゲームを正面向きで大きく、
/// 左右に前後のパッケージを重ねて傾けて表示する。
class ShelfView extends StatefulWidget {
  const ShelfView({super.key, required this.model});

  final LibraryModel model;

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  final AudioPlayer _flipPlayer = AudioPlayer();
  String _searchQuery = '';

  late final AnimationController _flipController;
  Animation<double> _flipAnimation = const AlwaysStoppedAnimation(0);

  /// 棚の中央位置（アニメーション中は選択インデックスへ連続的に補間される値）。
  double _animatedCenter = 0;

  /// 直近にアニメーション先として設定した選択インデックス。ソートや検索での
  /// 絞り込みなど、ユーザー操作以外での選択変化はアニメーションさせず即座に反映する。
  int _lastAnimatedTarget = -1;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(vsync: this)
      ..addListener(() {
        setState(() => _animatedCenter = _flipAnimation.value);
      });
    _flipPlayer.setPlayerMode(PlayerMode.lowLatency);
    final index = _selectedIndex;
    _animatedCenter = index < 0 ? 0 : index.toDouble();
    _lastAnimatedTarget = index;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _flipController.dispose();
    _flipPlayer.dispose();
    super.dispose();
  }

  List<Game> get _filteredGames {
    final games = widget.model.games;
    if (_searchQuery.isEmpty) return games;
    return games.where((g) => matchesQuery(g.title, _searchQuery)).toList();
  }

  int get _selectedIndex {
    final games = _filteredGames;
    if (games.isEmpty) return -1;
    final id = widget.model.selectedGameId;
    final index = games.indexWhere((g) => g.id == id);
    return index == -1 ? 0 : index;
  }

  /// [target] へ現在位置から補間するめくりアニメーションを開始する（仕様書 §5.2）。
  /// 連打時はアニメーション完了を待たず現在位置から新しい目標へ追従する。
  void _animateCenterTo(int target) {
    final start = _animatedCenter;
    _lastAnimatedTarget = target;
    final distance = (target - start).abs();
    if (distance < 0.001) return;
    _flipAnimation = Tween<double>(
      begin: start,
      end: target.toDouble(),
    ).animate(CurvedAnimation(parent: _flipController, curve: Curves.easeOut));
    final duration = _flipDurationPerCard * distance;
    _flipController
      ..duration = duration > _flipDurationMax ? _flipDurationMax : duration
      ..forward(from: 0);
    if (widget.model.soundEnabled) {
      unawaited(_playFlipSound());
    }
  }

  Future<void> _playFlipSound() async {
    try {
      await _flipPlayer.play(AssetSource('sounds/flip.wav'));
    } catch (_) {
      // 効果音が再生できない環境でも操作は継続する。
    }
  }

  Future<void> _selectIndex(int index) async {
    final games = _filteredGames;
    if (index < 0 || index >= games.length || index == _selectedIndex) return;
    _animateCenterTo(index);
    await widget.model.setSelectedGameId(games[index].id);
  }

  Future<void> _moveSelection(int delta) async {
    final games = _filteredGames;
    if (games.isEmpty) return;
    final newIndex = (_selectedIndex + delta).clamp(0, games.length - 1);
    await _selectIndex(newIndex);
  }

  Future<void> _moveToEdge({required bool toEnd}) async {
    final games = _filteredGames;
    if (games.isEmpty) return;
    await _selectIndex(toEnd ? games.length - 1 : 0);
  }

  Future<void> _launch(Game game) async {
    final result = await widget.model.launchGame(game);
    if (!result.isSuccess && mounted) {
      await showLaunchErrorDialog(context, result);
    }
  }

  Future<void> _launchSelected() async {
    final games = _filteredGames;
    final index = _selectedIndex;
    if (index < 0 || index >= games.length) return;
    await _launch(games[index]);
  }

  /// 中央のゲームを詳細画面で開く（クリック）。カバーは Hero で繋がる。
  Future<void> _openDetail(Game game) {
    return showGameDetailView(
      context: context,
      model: widget.model,
      game: game,
    );
  }

  void _clearSearch() {
    if (_searchQuery.isEmpty) return;
    setState(() => _searchQuery = '');
  }

  void _appendToSearch(String character) {
    setState(() => _searchQuery += character);
  }

  void _backspaceSearch() {
    if (_searchQuery.isEmpty) return;
    setState(
      () => _searchQuery = _searchQuery.substring(0, _searchQuery.length - 1),
    );
  }

  Future<void> _cycleSortOrder() async {
    final next = widget.model.sortOrder == SortOrder.recentlyPlayed
        ? SortOrder.title
        : SortOrder.recentlyPlayed;
    await widget.model.setSortOrder(next);
  }

  Future<void> _showContextMenu(Offset globalPosition, Game game) async {
    final selected = await showMacMenu<String>(
      context: context,
      position: globalPosition,
      minWidth: 160,
      items: const [
        MacMenuItem(value: 'edit', label: '編集'),
        MacMenuItem(value: 'delete', label: '削除', isDestructive: true),
      ],
    );
    if (!mounted) return;
    if (selected == 'edit') {
      await showGameDialog(
        context: context,
        model: widget.model,
        existingGame: game,
      );
    } else if (selected == 'delete') {
      await confirmAndDeleteGame(context, widget.model, game);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _moveSelection(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _moveSelection(1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        _moveToEdge(toEnd: false);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.end:
        _moveToEdge(toEnd: true);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        _launchSelected();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        _clearSearch();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.backspace:
        _backspaceSearch();
        return KeyEventResult.handled;
    }
    final character = event.character;
    if (character != null &&
        character.isNotEmpty &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      _appendToSearch(character);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy.abs() > event.scrollDelta.dx.abs()
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    if (delta > 0) {
      _moveSelection(1);
    } else if (delta < 0) {
      _moveSelection(-1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final games = _filteredGames;
    final selectedIndex = _selectedIndex;

    // ソート・検索絞り込みなど、ユーザーのめくり操作を介さない選択変化は
    // アニメーションさせず即座に位置を合わせる。
    if (selectedIndex >= 0 && selectedIndex != _lastAnimatedTarget) {
      _animatedCenter = selectedIndex.toDouble();
      _lastAnimatedTarget = selectedIndex;
    }

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        child: Stack(
          children: [
            Column(
              children: [
                if (_searchQuery.isNotEmpty) _buildSearchBar(),
                Expanded(
                  child: games.isEmpty
                      ? Center(
                          child: Text(
                            '該当するゲームがありません',
                            style: TextStyle(
                              fontSize: 13,
                              color: CupertinoDynamicColor.resolve(
                                CupertinoColors.secondaryLabel,
                                context,
                              ),
                            ),
                          ),
                        )
                      : _buildCoverFlow(games, _animatedCenter),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    games.isEmpty ? '' : games[selectedIndex].title,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: CupertinoDynamicColor.resolve(
                        CupertinoColors.label,
                        context,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Positioned(right: 12, bottom: 12, child: _buildSortToggle()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: CupertinoDynamicColor.resolve(
            CupertinoColors.secondarySystemBackground,
            context,
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: 0.5,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.systemGrey3,
              context,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              CupertinoIcons.search,
              size: 14,
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.secondaryLabel,
                context,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(_searchQuery, style: macBodyStyle(context))),
            Text('Esc で解除', style: macCaptionStyle(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildSortToggle() {
    final isRecent = widget.model.sortOrder == SortOrder.recentlyPlayed;
    return MacButton(
      label: isRecent ? '最近遊んだ順' : 'タイトル順',
      icon: isRecent ? CupertinoIcons.clock : CupertinoIcons.textformat,
      onPressed: _cycleSortOrder,
    );
  }

  Widget _buildCoverFlow(List<Game> games, double center) {
    const cardWidth = 180.0;
    const cardHeight = 250.0;
    const spacing = 100.0;
    const maxSideItems = 8;

    final centerRound = center.round();
    final indices = [
      for (
        var i = centerRound - maxSideItems;
        i <= centerRound + maxSideItems;
        i++
      )
        if (i >= 0 && i < games.length) i,
    ]..sort((a, b) => (b - center).abs().compareTo((a - center).abs()));

    return Center(
      child: SizedBox(
        width: double.infinity,
        height: cardHeight + 20,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            for (final index in indices)
              _buildCard(
                games[index],
                index,
                index - center,
                cardWidth,
                cardHeight,
                spacing,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(
    Game game,
    int index,
    double offset,
    double width,
    double height,
    double spacing,
  ) {
    final absOffset = offset.abs();
    final translateX = offset * spacing;
    final angle = -0.55 * offset.clamp(-1.0, 1.0);
    final scale = (1.0 - 0.1 * absOffset).clamp(0.5, 1.0);
    final opacity = (1.0 - 0.12 * absOffset).clamp(0.3, 1.0);

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0015)
        ..translateByDouble(translateX, 0.0, 0.0, 1.0)
        ..scaleByDouble(scale, scale, scale, 1.0)
        ..rotateY(angle),
      child: Opacity(
        opacity: opacity,
        child: RepaintBoundary(
          child: GestureDetector(
            // 中央のカードはクリックで詳細画面へ、左右のカードはクリックで
            // 中央へ送る（ダブルクリックはどのカードでも即起動）。
            onTap: () {
              if (index == _selectedIndex) {
                _openDetail(game);
              } else {
                _selectIndex(index);
              }
            },
            onDoubleTap: () async {
              await _selectIndex(index);
              await _launch(game);
            },
            onSecondaryTapDown: (details) =>
                _showContextMenu(details.globalPosition, game),
            child: Hero(
              tag: gameCoverHeroTag(game.id),
              child: GameCase(
                model: widget.model,
                game: game,
                width: width,
                height: height,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
