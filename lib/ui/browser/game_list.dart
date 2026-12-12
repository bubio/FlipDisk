import 'package:cupertino_ui/cupertino_ui.dart';

import '../../models/game.dart';

/// 一覧の行高（仕様書 §5.1）。
const gameListRowHeight = 24.0;

/// iTunes の曲リストに相当するゲーム一覧（仕様書 §5.1）。
/// 1,100 本規模を想定し、`ListView.builder` で遅延生成する。
class GameListView extends StatefulWidget {
  const GameListView({
    super.key,
    required this.games,
    required this.selectedGameId,
    required this.emulatorNames,
    required this.onSelect,
    required this.onLaunch,
    required this.onContextMenu,
  });

  final List<Game> games;
  final String? selectedGameId;
  final Map<String, String> emulatorNames;
  final ValueChanged<Game> onSelect;
  final ValueChanged<Game> onLaunch;
  final void Function(Game game, Offset globalPosition) onContextMenu;

  @override
  State<GameListView> createState() => _GameListViewState();
}

class _GameListViewState extends State<GameListView> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // 前回選択していたゲームが一覧の先頭付近に無くても見える位置で開く。
    final index = widget.games.indexWhere(
      (game) => game.id == widget.selectedGameId,
    );
    if (index >= 0) _ensureVisible(index);
  }

  @override
  void didUpdateWidget(covariant GameListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.games.indexWhere(
      (game) => game.id == widget.selectedGameId,
    );
    if (index < 0) return;
    final oldIndex = oldWidget.games.indexWhere(
      (game) => game.id == oldWidget.selectedGameId,
    );
    // 選択そのものが変わったときと、検索・ソートで選択行の位置が
    // 変わったときだけ追従する（単なる再描画でスクロールを奪わない）。
    if (oldWidget.selectedGameId != widget.selectedGameId ||
        oldIndex != index) {
      _ensureVisible(index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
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
      if (top - margin < viewTop) {
        _controller.animateTo(
          (top - margin).clamp(0.0, position.maxScrollExtent),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
        );
      } else if (bottom + margin > viewBottom) {
        _controller.animateTo(
          (bottom + margin - position.viewportDimension).clamp(
            0.0,
            position.maxScrollExtent,
          ),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Column(
          children: [
            _ListHeader(compact: compact),
            Expanded(
              child: widget.games.isEmpty
                  ? Center(
                      child: Text(
                        '該当するゲームがありません',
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
                          selected: game.id == widget.selectedGameId,
                          emulatorName:
                              widget.emulatorNames[game.emulatorId] ?? '—',
                          onSelect: () => widget.onSelect(game),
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
  const _ListHeader({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: CupertinoDynamicColor.resolve(
        CupertinoColors.secondaryLabel,
        context,
      ),
    );
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 10),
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
        children: [
          Expanded(flex: 5, child: Text('タイトル', style: style)),
          Expanded(flex: 2, child: Text('発売年', style: style)),
          if (!compact) ...[
            Expanded(flex: 3, child: Text('発売元', style: style)),
            Expanded(flex: 2, child: Text('ジャンル', style: style)),
          ],
          Expanded(flex: 2, child: Text('エミュレータ', style: style)),
          Expanded(flex: 2, child: Text('最終プレイ', style: style)),
        ],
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
    required this.emulatorName,
    required this.onSelect,
    required this.onLaunch,
    required this.onContextMenu,
  });

  final Game game;
  final bool compact;
  final bool selected;
  final String emulatorName;
  final VoidCallback onSelect;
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
        // 認識待ちで選択が遅れないようにする。
        onPointerDown: (_) => widget.onSelect(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: widget.onLaunch,
          onSecondaryTapDown: (details) =>
              widget.onContextMenu(details.globalPosition),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: selected
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.activeBlue,
                    context,
                  )
                : _hovered
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.systemFill,
                    context,
                  )
                : null,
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
                cell(2, _formatLastPlayed(widget.game.lastPlayedAt)),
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

String _formatLastPlayed(DateTime? lastPlayedAt) {
  if (lastPlayedAt == null) return '—';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final played = DateTime(
    lastPlayedAt.year,
    lastPlayedAt.month,
    lastPlayedAt.day,
  );
  final days = today.difference(played).inDays;
  if (days <= 0) return '今日';
  if (days == 1) return '昨日';
  if (days < 7) return '$days日前';
  return '${lastPlayedAt.year}/'
      '${lastPlayedAt.month.toString().padLeft(2, '0')}/'
      '${lastPlayedAt.day.toString().padLeft(2, '0')}';
}
