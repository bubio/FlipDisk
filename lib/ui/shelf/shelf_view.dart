import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../library_model.dart';
import '../../models/game.dart';
import '../../models/library_data.dart';
import '../../services/search.dart';
import '../dialogs/error_dialog.dart';
import '../dialogs/game_dialog.dart';
import 'game_case.dart';

/// Cover Flow 型の棚（仕様書 §5.1）。中央に選択中ゲームを正面向きで大きく、
/// 左右に前後のパッケージを重ねて傾けて表示する。
class ShelfView extends StatefulWidget {
  const ShelfView({super.key, required this.model});

  final LibraryModel model;

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView> {
  final FocusNode _focusNode = FocusNode();
  String _searchQuery = '';

  @override
  void dispose() {
    _focusNode.dispose();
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

  Future<void> _moveSelection(int delta) async {
    final games = _filteredGames;
    if (games.isEmpty) return;
    final newIndex = (_selectedIndex + delta).clamp(0, games.length - 1);
    await widget.model.setSelectedGameId(games[newIndex].id);
  }

  Future<void> _moveToEdge({required bool toEnd}) async {
    final games = _filteredGames;
    if (games.isEmpty) return;
    await widget.model.setSelectedGameId(
      toEnd ? games.last.id : games.first.id,
    );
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
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: const [
        PopupMenuItem(value: 'edit', child: Text('編集')),
        PopupMenuItem(value: 'delete', child: Text('削除')),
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
                      ? const Center(child: Text('該当するゲームがありません'))
                      : _buildCoverFlow(games, selectedIndex),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    games.isEmpty ? '' : games[selectedIndex].title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            Positioned(right: 8, bottom: 8, child: _buildSortToggle()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          const Icon(Icons.search, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(_searchQuery)),
          const Text('Esc で解除', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildSortToggle() {
    final isRecent = widget.model.sortOrder == SortOrder.recentlyPlayed;
    return TextButton.icon(
      onPressed: _cycleSortOrder,
      icon: Icon(isRecent ? Icons.history : Icons.sort_by_alpha),
      label: Text(isRecent ? '最近遊んだ順' : 'タイトル順'),
    );
  }

  Widget _buildCoverFlow(List<Game> games, int selectedIndex) {
    const cardWidth = 180.0;
    const cardHeight = 250.0;
    const spacing = 100.0;
    const maxSideItems = 8;

    final offsets = [for (var o = -maxSideItems; o <= maxSideItems; o++) o]
      ..sort((a, b) => b.abs().compareTo(a.abs()));

    return Center(
      child: SizedBox(
        width: double.infinity,
        height: cardHeight + 20,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            for (final offset in offsets)
              if (selectedIndex + offset >= 0 &&
                  selectedIndex + offset < games.length)
                _buildCard(
                  games[selectedIndex + offset],
                  offset,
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
    int offset,
    double width,
    double height,
    double spacing,
  ) {
    final isCenter = offset == 0;
    final absOffset = offset.abs();
    final translateX = offset * spacing;
    final angle = isCenter ? 0.0 : (offset > 0 ? -0.55 : 0.55);
    final scale = isCenter ? 1.0 : (1.0 - 0.1 * absOffset).clamp(0.5, 1.0);
    final opacity = isCenter ? 1.0 : (1.0 - 0.12 * absOffset).clamp(0.3, 1.0);

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0015)
        ..translateByDouble(translateX, 0.0, 0.0, 1.0)
        ..scaleByDouble(scale, scale, scale, 1.0)
        ..rotateY(angle),
      child: Opacity(
        opacity: opacity,
        child: GestureDetector(
          onTap: () => widget.model.setSelectedGameId(game.id),
          onDoubleTap: () async {
            if (!isCenter) {
              await widget.model.setSelectedGameId(game.id);
            }
            await _launch(game);
          },
          onSecondaryTapDown: (details) =>
              _showContextMenu(details.globalPosition, game),
          child: GameCase(
            model: widget.model,
            game: game,
            width: width,
            height: height,
          ),
        ),
      ),
    );
  }
}
