import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';

import '../../i18n/app_strings.dart';
import '../../models/game.dart';
import '../../models/library_data.dart';

/// 一覧の行高（仕様書 §5.1）。
const gameListRowHeight = 24.0;

/// iTunes の曲リストに相当するゲーム一覧（仕様書 §5.1）。
/// 1,100 本規模を想定し、`ListView.builder` で遅延生成する。
class GameListView extends StatefulWidget {
  const GameListView({
    super.key,
    required this.games,
    required this.selectedGameIds,
    required this.activeGameId,
    required this.emulatorNames,
    required this.sortKey,
    required this.sortAscending,
    required this.onSelect,
    required this.onToggleSelect,
    required this.onRangeSelect,
    required this.onLaunch,
    required this.onSort,
    required this.onContextMenu,
    this.scrollController,
  });

  final List<Game> games;
  final Set<String> selectedGameIds;

  /// フロー中央のゲーム。複数選択中は最後に操作した行がこれになる。
  final String? activeGameId;
  final Map<String, String> emulatorNames;
  final GameSortKey sortKey;
  final bool sortAscending;
  final ValueChanged<Game> onSelect;
  final ValueChanged<Game> onToggleSelect;
  final ValueChanged<Game> onRangeSelect;
  final ValueChanged<Game> onLaunch;
  final ValueChanged<GameSortKey> onSort;
  final void Function(Game game, Offset globalPosition) onContextMenu;

  /// 親からスクロールを操作したいとき（Page Up/Down）に渡す。省略時は内部で持つ。
  final ScrollController? scrollController;

  @override
  State<GameListView> createState() => _GameListViewState();
}

class _GameListViewState extends State<GameListView> {
  final ScrollController _ownController = ScrollController();
  ScrollController get _controller => widget.scrollController ?? _ownController;

  @override
  void initState() {
    super.initState();
    // 前回選択していたゲームが一覧の先頭付近に無くても見える位置で開く。
    final index = widget.games.indexWhere(
      (game) => game.id == widget.activeGameId,
    );
    if (index >= 0) _ensureVisible(index);
  }

  @override
  void didUpdateWidget(covariant GameListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.games.indexWhere(
      (game) => game.id == widget.activeGameId,
    );
    if (index < 0) return;
    final oldIndex = oldWidget.games.indexWhere(
      (game) => game.id == oldWidget.activeGameId,
    );
    // 選択そのものが変わったときと、検索・ソートで選択行の位置が
    // 変わったときだけ追従する（単なる再描画でスクロールを奪わない）。
    if (oldWidget.activeGameId != widget.activeGameId || oldIndex != index) {
      _ensureVisible(index);
    }
  }

  @override
  void dispose() {
    _ownController.dispose();
    super.dispose();
  }

  /// 選択行が画面外にあるときだけ、見える位置までスクロールする。
  /// フローやキーボードで選択を動かしたときに一覧が追従する。
  void _ensureVisible(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final position = _controller.position;
      final top = index * gameListRowHeight;
      final bottom = top + gameListRowHeight;
      final viewTop = position.pixels;
      final viewBottom = viewTop + position.viewportDimension;
      // 選択行が端に張り付かないよう、前後 3 行ぶんの余白を残す。
      const margin = gameListRowHeight * 3;
      double? target;
      if (top - margin < viewTop) {
        target = top - margin;
      } else if (bottom + margin > viewBottom) {
        target = bottom + margin - position.viewportDimension;
      }
      if (target == null) return;
      target = target.clamp(0.0, position.maxScrollExtent);
      // 1 行ずつの移動（矢印キー・キーリピート）はアニメーションさせず即座に
      // 追従する。アニメーションだと連続入力のたびに目標が追いかけ直しになり、
      // カーソルが画面外へ逃げて遅れて見える。大きく飛ぶとき（Home/End・
      // フローの大きなめくり）だけ滑らかにスクロールする。
      if ((target - position.pixels).abs() <= gameListRowHeight * 3) {
        _controller.jumpTo(target);
      } else {
        _controller.animateTo(
          target,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Column(
          children: [
            _ListHeader(
              compact: compact,
              sortKey: widget.sortKey,
              sortAscending: widget.sortAscending,
              onSort: widget.onSort,
            ),
            Expanded(
              child: widget.games.isEmpty
                  ? Center(
                      child: Text(
                        strings.noMatchingGames,
                        style: TextStyle(
                          fontSize: 12,
                          color: CupertinoDynamicColor.resolve(
                            CupertinoColors.secondaryLabel,
                            context,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _controller,
                      padding: EdgeInsets.zero,
                      itemExtent: gameListRowHeight,
                      itemCount: widget.games.length,
                      itemBuilder: (context, index) {
                        final game = widget.games[index];
                        return _GameRow(
                          key: ValueKey('game-row-${game.id}'),
                          game: game,
                          compact: compact,
                          selected: widget.selectedGameIds.contains(game.id),
                          active: game.id == widget.activeGameId,
                          emulatorName:
                              widget.emulatorNames[game.emulatorId] ?? '—',
                          onSelect: () => widget.onSelect(game),
                          onToggleSelect: () => widget.onToggleSelect(game),
                          onRangeSelect: () => widget.onRangeSelect(game),
                          onLaunch: () => widget.onLaunch(game),
                          onContextMenu: (position) =>
                              widget.onContextMenu(game, position),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.compact,
    required this.sortKey,
    required this.sortAscending,
    required this.onSort,
  });

  final bool compact;
  final GameSortKey sortKey;
  final bool sortAscending;
  final ValueChanged<GameSortKey> onSort;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: CupertinoDynamicColor.resolve(
        CupertinoColors.secondaryLabel,
        context,
      ),
    );
    Widget cell(int flex, String label, GameSortKey key) => Expanded(
      flex: flex,
      child: _SortHeaderCell(
        label: label,
        style: style,
        active: sortKey == key,
        ascending: sortAscending,
        onTap: () => onSort(key),
      ),
    );

    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: CupertinoDynamicColor.resolve(
          CupertinoColors.secondarySystemBackground,
          context,
        ),
        border: Border(
          bottom: BorderSide(
            width: 0.5,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.separator,
              context,
            ),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cell(5, strings.columnTitle, GameSortKey.title),
          cell(2, strings.columnReleaseYear, GameSortKey.releaseYear),
          if (!compact) ...[
            cell(3, strings.columnPublisher, GameSortKey.publisher),
            cell(2, strings.columnGenre, GameSortKey.genre),
          ],
          cell(2, strings.columnEmulator, GameSortKey.emulator),
          cell(2, strings.columnLastPlayed, GameSortKey.lastPlayed),
        ],
      ),
    );
  }
}

/// ヘッダの 1 列。クリックでその列の昇順・降順を切り替える。
/// 有効な列だけ矢印を出し、ラベルの位置が動かないよう矢印の幅は常に確保する。
class _SortHeaderCell extends StatefulWidget {
  const _SortHeaderCell({
    required this.label,
    required this.style,
    required this.active,
    required this.ascending,
    required this.onTap,
  });

  final String label;
  final TextStyle style;
  final bool active;
  final bool ascending;
  final VoidCallback onTap;

  @override
  State<_SortHeaderCell> createState() => _SortHeaderCellState();
}

class _SortHeaderCellState extends State<_SortHeaderCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColor = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    final color = widget.active
        ? activeColor
        : CupertinoDynamicColor.resolve(
            _hovered ? CupertinoColors.label : CupertinoColors.secondaryLabel,
            context,
          );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(
            color: _hovered
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.systemFill,
                    context,
                  )
                : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: widget.style.copyWith(color: color),
                ),
              ),
              SizedBox(
                width: 12,
                child: widget.active
                    ? Icon(
                        widget.ascending
                            ? CupertinoIcons.arrow_up
                            : CupertinoIcons.arrow_down,
                        size: 9,
                        color: color,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameRow extends StatefulWidget {
  const _GameRow({
    super.key,
    required this.game,
    required this.compact,
    required this.selected,
    required this.active,
    required this.emulatorName,
    required this.onSelect,
    required this.onToggleSelect,
    required this.onRangeSelect,
    required this.onLaunch,
    required this.onContextMenu,
  });

  final Game game;
  final bool compact;
  final bool selected;
  final bool active;
  final String emulatorName;
  final VoidCallback onSelect;
  final VoidCallback onToggleSelect;
  final VoidCallback onRangeSelect;
  final VoidCallback onLaunch;
  final ValueChanged<Offset> onContextMenu;

  @override
  State<_GameRow> createState() => _GameRowState();
}

class _GameRowState extends State<_GameRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final textColor = selected
        ? CupertinoColors.white
        : CupertinoDynamicColor.resolve(CupertinoColors.label, context);
    final secondaryColor = selected
        ? const Color(0xD9FFFFFF)
        : CupertinoDynamicColor.resolve(
            CupertinoColors.secondaryLabel,
            context,
          );

    Widget cell(int flex, String text) => Expanded(
      flex: flex,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: secondaryColor),
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        // 単クリックは pointer down で即選択し、ダブルクリック起動の
        // 認識待ちで選択が遅れないようにする。Shift / Cmd / Ctrl は
        // macOS 標準の複数選択に合わせる。
        onPointerDown: (event) {
          if ((event.buttons & kPrimaryButton) == 0) return;
          final keyboard = HardwareKeyboard.instance;
          if (keyboard.isShiftPressed) {
            widget.onRangeSelect();
          } else if (keyboard.isMetaPressed || keyboard.isControlPressed) {
            widget.onToggleSelect();
          } else {
            widget.onSelect();
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: widget.onLaunch,
          onSecondaryTapDown: (details) =>
              widget.onContextMenu(details.globalPosition),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: selected
                ? BoxDecoration(
                    color: CupertinoDynamicColor.resolve(
                      CupertinoColors.activeBlue,
                      context,
                    ),
                    border: widget.active && widget.selected
                        ? Border.all(color: const Color(0xCCFFFFFF), width: 1)
                        : null,
                  )
                : BoxDecoration(
                    color: _hovered
                        ? CupertinoDynamicColor.resolve(
                            CupertinoColors.systemFill,
                            context,
                          )
                        : null,
                  ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    widget.game.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: textColor,
                    ),
                  ),
                ),
                cell(2, _formatRelease(widget.game)),
                if (!widget.compact) ...[
                  cell(3, widget.game.publisher ?? ''),
                  cell(2, widget.game.genre ?? ''),
                ],
                cell(2, widget.emulatorName),
                cell(2, _formatLastPlayed(context, widget.game.lastPlayedAt)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatRelease(Game game) {
  final year = game.releaseYear;
  if (year == null) return '';
  final month = game.releaseMonth;
  if (month == null) return '$year';
  return '$year/${month.toString().padLeft(2, '0')}';
}

String _formatLastPlayed(BuildContext context, DateTime? lastPlayedAt) {
  if (lastPlayedAt == null) return '—';
  final strings = AppStrings.of(context);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final played = DateTime(
    lastPlayedAt.year,
    lastPlayedAt.month,
    lastPlayedAt.day,
  );
  final days = today.difference(played).inDays;
  if (days <= 0) return strings.today;
  if (days == 1) return strings.yesterday;
  if (days < 7) return strings.daysAgo(days);
  return '${lastPlayedAt.year}/'
      '${lastPlayedAt.month.toString().padLeft(2, '0')}/'
      '${lastPlayedAt.day.toString().padLeft(2, '0')}';
}
