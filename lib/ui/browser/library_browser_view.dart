import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/game.dart';
import '../../models/library_data.dart';
import '../../services/reveal.dart';
import '../../services/search.dart';
import '../common/mac_controls.dart';
import '../common/mac_menu.dart';
import '../detail/game_detail_view.dart';
import '../dialogs/bulk_edit_dialog.dart';
import '../dialogs/error_dialog.dart';
import '../dialogs/export_dialog.dart';
import '../dialogs/game_dialog.dart';
import '../shelf/case_flow_view.dart';
import 'game_list.dart';
import 'source_list.dart';

/// メイン画面の 3 部構成（仕様書 §5.1）。
///
/// 左にソース一覧（すべて / エミュレータ別）、上に Cover Flow、下にゲーム一覧を
/// 置く。一覧では複数選択でき、フローは最後に選んだ（アクティブな）ゲームを
/// 中央に表示する。フローのめくりや矢印キーの移動は単一選択に戻す。
class LibraryBrowserView extends StatefulWidget {
  const LibraryBrowserView({
    super.key,
    required this.model,
    required this.searchQuery,
    required this.onSearchChanged,
  });

  final LibraryModel model;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  @override
  State<LibraryBrowserView> createState() => _LibraryBrowserViewState();
}

class _LibraryBrowserViewState extends State<LibraryBrowserView> {
  final FocusNode _focusNode = FocusNode();
  final ScrollController _listScroll = ScrollController();

  /// 左ペイン（ソース一覧）の幅。境界のドラッグで変える（初期値＝最小値）。
  /// 最大はメイン領域の半分まで。
  static const double _sourceMinWidth = LibraryData.defaultSourcePaneWidth;

  double _sourceWidth = _sourceMinWidth;

  /// 下の一覧が占める高さの割合（初期 45%。仕様書 §5.1）。
  double _listFraction = LibraryData.defaultListFraction;

  /// null は「すべてのゲーム」。
  SourceSelection _selection = const SourceSelection.all();

  @override
  void initState() {
    super.initState();
    // 前回終了時のスプリット状態を復元する。
    _sourceWidth = widget.model.sourcePaneWidth;
    _listFraction = widget.model.listFraction;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  List<Game> get _games {
    var games = widget.model.games;
    final selection = _selection;
    switch (selection.dimension) {
      case SourceDimension.all:
        break;
      case SourceDimension.emulator:
        games = games
            .where((game) => game.emulatorId == selection.value)
            .toList();
      case SourceDimension.genre:
        games = games
            .where((game) => _groupOf(game.genre) == selection.value)
            .toList();
      case SourceDimension.publisher:
        games = games
            .where((game) => _groupOf(game.publisher) == selection.value)
            .toList();
    }
    if (widget.searchQuery.isNotEmpty) {
      games = games
          .where((game) => matchesQuery(game.title, widget.searchQuery))
          .toList();
    }
    return games;
  }

  /// フロー中央に表示するゲームの位置。選択中のゲームが絞り込み結果に無い
  /// 場合は先頭を仮の位置にする（仕様書 §5.1）。
  int _activeIndex(List<Game> games) {
    if (games.isEmpty) return -1;
    final index = games.indexWhere(
      (game) => game.id == widget.model.selectedGameId,
    );
    return index == -1 ? 0 : index;
  }

  Future<void> _selectIndex(int index) async {
    final games = _games;
    if (index < 0 || index >= games.length) return;
    await widget.model.setSelectedGameId(games[index].id);
  }

  Future<void> _launch(Game game) async {
    final result = await widget.model.launchGame(game);
    if (!result.isSuccess && mounted) {
      await showLaunchErrorDialog(context, result);
    }
  }

  Future<void> _launchSelected() async {
    final games = _games;
    final index = _activeIndex(games);
    if (index < 0) return;
    await _launch(games[index]);
  }

  Future<void> _openDetail(Game game) {
    return showGameDetailView(
      context: context,
      model: widget.model,
      game: game,
    );
  }

  /// ROM の置き場所を OS のファイルマネージャで開く
  /// （macOS は Finder、Windows はエクスプローラ、Linux は親フォルダ）。
  Future<void> _revealInFileManager(Game game) async {
    final success = await revealInFileManager(game.romPath);
    if (!success && mounted) {
      await showRevealErrorDialog(context, game.romPath);
    }
  }

  Future<void> _showContextMenu(Game game, Offset globalPosition) async {
    // 選択されていないゲームを右クリックしたときは、そのゲームだけを選ぶ。
    // 複数選択中の行を右クリックしたときは選択を保つ。
    if (!widget.model.isGameSelected(game.id)) {
      await widget.model.setSelectedGameId(game.id);
    }
    if (!mounted) return;
    final strings = AppStrings.of(context);
    final selected = await showMacMenu<String>(
      context: context,
      position: globalPosition,
      minWidth: 160,
      items: [
        MacMenuItem(value: 'detail', label: strings.details),
        MacMenuItem(value: 'reveal', label: strings.revealInFileManager),
        MacMenuItem(value: 'export', label: strings.exportMenuLabel),
        MacMenuItem(value: 'edit', label: strings.edit),
        MacMenuItem(
          value: 'delete',
          label: strings.delete,
          isDestructive: true,
        ),
      ],
    );
    if (!mounted) return;
    if (selected == 'detail') {
      await _openDetail(game);
    } else if (selected == 'reveal') {
      await _revealInFileManager(game);
    } else if (selected == 'export') {
      await showExportDialog(
        context: context,
        model: widget.model,
        games: widget.model.selectedGames,
      );
    } else if (selected == 'edit' && widget.model.selectedGames.length > 1) {
      await showBulkEditDialog(
        context: context,
        model: widget.model,
        games: widget.model.selectedGames,
      );
    } else if (selected == 'edit') {
      await showGameDialog(
        context: context,
        model: widget.model,
        existingGame: game,
      );
    } else if (selected == 'delete') {
      final targets = widget.model.selectedGames;
      if (targets.length > 1) {
        await confirmAndDeleteGames(context, widget.model, targets);
      } else {
        await confirmAndDeleteGame(context, widget.model, game);
      }
    }
  }

  void _appendToSearch(String character) {
    widget.onSearchChanged(widget.searchQuery + character);
  }

  /// 一覧で選択中のゲーム（複数選択含む）を確認のうえ削除する。
  Future<void> _deleteSelected() async {
    final games = _games;
    final index = _activeIndex(games);
    if (index < 0) return;
    final visibleIds = games.map((game) => game.id).toSet();
    var targets = widget.model.selectedGames
        .where((game) => visibleIds.contains(game.id))
        .toList();
    if (targets.isEmpty) targets = [games[index]];
    await confirmAndDeleteGames(context, widget.model, targets);
  }

  void _backspaceSearch() {
    if (widget.searchQuery.isEmpty) return;
    widget.onSearchChanged(
      widget.searchQuery.substring(0, widget.searchQuery.length - 1),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    // キーリピート（長押し）も受け付ける。起動・削除のように 1 回だけ実行
    // したい操作は、リピートでは何もしない。
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isRepeat = event is KeyRepeatEvent;
    final keyboard = HardwareKeyboard.instance;
    final primaryModifier = keyboard.isMetaPressed || keyboard.isControlPressed;
    final extend = keyboard.isShiftPressed;
    if (primaryModifier && event.logicalKey == LogicalKeyboardKey.keyA) {
      widget.model.selectAllGames(_games);
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowUp:
        _moveSelection(-1, extend: extend);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.arrowDown:
        _moveSelection(1, extend: extend);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        _moveSelectionTo(0, extend: extend);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.end:
        _moveSelectionTo(_games.length - 1, extend: extend);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageUp:
        _scrollListByPage(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageDown:
        _scrollListByPage(1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        if (!isRepeat) _launchSelected();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        if (widget.searchQuery.isNotEmpty) {
          widget.onSearchChanged('');
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      case LogicalKeyboardKey.delete:
        if (!isRepeat) _deleteSelected();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.backspace:
        // 検索語があるときは 1 文字消す。空のときは Delete と同じく削除。
        // （macOS の「delete」キーは backspace として届く）
        if (widget.searchQuery.isEmpty) {
          if (!isRepeat) _deleteSelected();
        } else {
          _backspaceSearch();
        }
        return KeyEventResult.handled;
    }
    final character = event.character;
    if (character != null && character.isNotEmpty && !primaryModifier) {
      _appendToSearch(character);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Page Up / Page Down。選択（カーソル）は動かさず、一覧を 1 ページ分
  /// （1 行重ねる）スクロールするだけ。
  void _scrollListByPage(int direction) {
    if (!_listScroll.hasClients) return;
    final position = _listScroll.position;
    final page = position.viewportDimension - gameListRowHeight;
    final target = (position.pixels + direction * page).clamp(
      0.0,
      position.maxScrollExtent,
    );
    _listScroll.jumpTo(target);
  }

  void _moveSelection(int delta, {bool extend = false}) {
    final games = _games;
    if (games.isEmpty) return;
    final index = _activeIndex(games);
    _moveSelectionTo(
      (index + delta).clamp(0, games.length - 1),
      extend: extend,
    );
  }

  void _moveSelectionTo(int index, {bool extend = false}) {
    final games = _games;
    if (index < 0 || index >= games.length) return;
    if (extend) {
      widget.model.selectGameRange(games, games[index].id);
    } else {
      _selectIndex(index);
    }
  }

  void _selectSource(SourceSelection selection) {
    if (_selection == selection) return;
    setState(() => _selection = selection);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        // 一覧やフローを操作したらキーボードの主導権をブラウザへ戻す
        // （検索欄にフォーカスが残ったまま矢印キーを奪われないように）。
        onPointerDown: (_) => _focusNode.requestFocus(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showSources = constraints.maxWidth >= 900;
            final maxSourceWidth = constraints.maxWidth / 2;
            final sourceWidth = _sourceWidth
                .clamp(_sourceMinWidth, maxSourceWidth)
                .toDouble();
            final games = _games;
            final selectedIndex = _activeIndex(games);
            final activeGameId = selectedIndex == -1
                ? null
                : games[selectedIndex].id;
            final visibleIds = games.map((game) => game.id).toSet();
            final selectedGameIds = widget.model.selectedGameIds
                .where(visibleIds.contains)
                .toSet();
            if (selectedGameIds.isEmpty && activeGameId != null) {
              selectedGameIds.add(activeGameId);
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              widget.model.reconcileSelection(games);
            });
            final emulatorNames = {
              for (final emulator in widget.model.emulators)
                emulator.id: emulator.name,
            };

            return Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (showSources) ...[
                        SizedBox(
                          key: const ValueKey('source-pane'),
                          width: sourceWidth,
                          child: SourceListView(
                            emulators: widget.model.emulators,
                            games: widget.model.games,
                            selection: _selection,
                            onSelect: _selectSource,
                          ),
                        ),
                        _SplitHandle(
                          key: const ValueKey('source-width-handle'),
                          thickness: 8,
                          vertical: true,
                          onDrag: (deltaX) {
                            setState(() {
                              _sourceWidth = (sourceWidth + deltaX)
                                  .clamp(_sourceMinWidth, maxSourceWidth)
                                  .toDouble();
                            });
                          },
                          onDragEnd: () =>
                              widget.model.setSourcePaneWidth(_sourceWidth),
                        ),
                      ],
                      Expanded(
                        child: _buildMainPane(
                          games,
                          selectedIndex,
                          activeGameId,
                          selectedGameIds,
                          emulatorNames,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStatusBar(games, selectedGameIds.length),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainPane(
    List<Game> games,
    int selectedIndex,
    String? activeGameId,
    Set<String> selectedGameIds,
    Map<String, String> emulatorNames,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const minFlowHeight = 160.0;
        const minListHeight = 120.0;
        const handleHeight = 8.0;
        final available = constraints.maxHeight;
        final maxListHeight = (available - minFlowHeight - handleHeight).clamp(
          minListHeight,
          available,
        );
        final listHeight = (available * _listFraction)
            .clamp(minListHeight, maxListHeight)
            .toDouble();
        final flowHeight = available - listHeight - handleHeight;

        return Column(
          children: [
            SizedBox(
              height: flowHeight,
              child: CaseFlowView(
                model: widget.model,
                games: games,
                selectedIndex: selectedIndex,
                onSelect: _selectIndex,
                onLaunch: _launch,
                onOpenDetail: _openDetail,
                onContextMenu: _showContextMenu,
              ),
            ),
            _SplitHandle(
              key: const ValueKey('list-height-handle'),
              thickness: handleHeight,
              onDrag: (deltaY) {
                if (available <= 0) return;
                setState(() {
                  _listFraction = ((listHeight - deltaY) / available).clamp(
                    minListHeight / available,
                    maxListHeight / available,
                  );
                });
              },
              onDragEnd: () => widget.model.setListFraction(_listFraction),
            ),
            SizedBox(
              height: listHeight,
              child: GameListView(
                scrollController: _listScroll,
                games: games,
                selectedGameIds: selectedGameIds,
                activeGameId: activeGameId,
                emulatorNames: emulatorNames,
                sortKey: widget.model.sortKey,
                sortAscending: widget.model.sortAscending,
                onSelect: (game) => _selectIndex(games.indexOf(game)),
                onToggleSelect: (game) =>
                    widget.model.toggleGameSelection(game.id, games),
                onRangeSelect: (game) =>
                    widget.model.selectGameRange(games, game.id),
                onLaunch: _launch,
                onSort: widget.model.toggleSort,
                onContextMenu: _showContextMenu,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatusBar(List<Game> games, int selectedCount) {
    final strings = AppStrings.of(context);
    final status = games.isEmpty
        ? strings.statusEmpty
        : strings.statusSelection(games.length, selectedCount);
    // 幅 900px 未満ではソース一覧を畳むため、選択中のソース名をここでも示す。
    final sourceName = _sourceName;
    final statusText = sourceName == null ? status : '$sourceName  ·  $status';
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: CupertinoDynamicColor.resolve(
          CupertinoColors.secondarySystemBackground,
          context,
        ),
        border: Border(
          top: BorderSide(
            width: 0.5,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.separator,
              context,
            ),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: Text(statusText, style: macCaptionStyle(context))),
          Text(_sortLabel, style: macCaptionStyle(context)),
        ],
      ),
    );
  }

  /// ステータスバー用のソース名。`all` のときは表示しない。
  String? get _sourceName {
    final strings = AppStrings.of(context);
    final selection = _selection;
    switch (selection.dimension) {
      case SourceDimension.all:
        return null;
      case SourceDimension.emulator:
        return widget.model.emulatorById(selection.value!)?.name;
      case SourceDimension.genre:
        return strings.sourceGenre(selection.value!);
      case SourceDimension.publisher:
        return strings.sourcePublisher(selection.value!);
    }
  }

  String get _sortLabel {
    final strings = AppStrings.of(context);
    final name = switch (widget.model.sortKey) {
      GameSortKey.title => strings.columnTitle,
      GameSortKey.releaseYear => strings.columnReleaseYear,
      GameSortKey.publisher => strings.columnPublisher,
      GameSortKey.genre => strings.columnGenre,
      GameSortKey.emulator => strings.columnEmulator,
      GameSortKey.lastPlayed => strings.columnLastPlayed,
    };
    return '$name ${widget.model.sortAscending ? '▲' : '▼'}';
  }
}

/// グループ化用に前後空白を除いた値。空文字は未設定として扱う。
String? _groupOf(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// 2 ペインの境界をドラッグして幅・高さを変えるつまみ。
/// [vertical] が true なら縦棒（左右ドラッグで幅）、false なら横棒（上下ドラッグで高さ）。
class _SplitHandle extends StatefulWidget {
  const _SplitHandle({
    super.key,
    required this.thickness,
    required this.onDrag,
    this.onDragEnd,
    this.vertical = false,
  });

  final double thickness;
  final ValueChanged<double> onDrag;
  final VoidCallback? onDragEnd;
  final bool vertical;

  @override
  State<_SplitHandle> createState() => _SplitHandleState();
}

class _SplitHandleState extends State<_SplitHandle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = CupertinoDynamicColor.resolve(
      _hovered ? CupertinoColors.activeBlue : CupertinoColors.systemGrey3,
      context,
    );
    final vertical = widget.vertical;
    return MouseRegion(
      cursor: vertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: vertical
            ? (details) => widget.onDrag(details.delta.dx)
            : null,
        onHorizontalDragEnd: vertical ? (_) => widget.onDragEnd?.call() : null,
        onVerticalDragUpdate: vertical
            ? null
            : (details) => widget.onDrag(details.delta.dy),
        onVerticalDragEnd: vertical ? null : (_) => widget.onDragEnd?.call(),
        child: Container(
          width: vertical ? widget.thickness : null,
          height: vertical ? double.infinity : widget.thickness,
          color: CupertinoDynamicColor.resolve(
            CupertinoColors.systemBackground,
            context,
          ),
          child: Center(
            child: Container(
              width: vertical ? 3 : 40,
              height: vertical ? 40 : 3,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
