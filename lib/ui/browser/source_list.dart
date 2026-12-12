import 'package:cupertino_ui/cupertino_ui.dart';

import '../../models/emulator.dart';
import '../../models/game.dart';
import '../common/mac_controls.dart';

/// iTunes の「ソース」に相当する左側の一覧（仕様書 §5.1）。
/// 「すべてのゲーム」と、登録済みエミュレータ別の件数を表示する。
class SourceListView extends StatelessWidget {
  const SourceListView({
    super.key,
    required this.emulators,
    required this.games,
    required this.selectedEmulatorId,
    required this.onSelect,
  });

  final List<Emulator> emulators;
  final List<Game> games;

  /// null は「すべてのゲーム」。
  final String? selectedEmulatorId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final game in games) {
      counts.update(game.emulatorId, (value) => value + 1, ifAbsent: () => 1);
    }

    return Container(
      color: CupertinoDynamicColor.resolve(
        CupertinoColors.secondarySystemBackground,
        context,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: MacSectionLabel('ライブラリ'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              children: [
                _SourceRow(
                  label: 'すべてのゲーム',
                  icon: CupertinoIcons.square_grid_2x2,
                  count: games.length,
                  selected: selectedEmulatorId == null,
                  onTap: () => onSelect(null),
                ),
                for (final emulator in emulators)
                  if ((counts[emulator.id] ?? 0) > 0)
                    _SourceRow(
                      label: emulator.name,
                      icon: CupertinoIcons.game_controller,
                      count: counts[emulator.id]!,
                      selected: selectedEmulatorId == emulator.id,
                      onTap: () => onSelect(emulator.id),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceRow extends StatefulWidget {
  const _SourceRow({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SourceRow> createState() => _SourceRowState();
}

class _SourceRowState extends State<_SourceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    final label = widget.selected
        ? CupertinoColors.white
        : CupertinoDynamicColor.resolve(CupertinoColors.label, context);
    final secondary = widget.selected
        ? const Color(0xCCFFFFFF)
        : CupertinoDynamicColor.resolve(
            CupertinoColors.secondaryLabel,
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
          height: 24,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? accent
                : _hovered
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.systemFill,
                    context,
                  )
                : null,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 13, color: secondary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: label,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${widget.count}',
                style: TextStyle(fontSize: 11, color: secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
