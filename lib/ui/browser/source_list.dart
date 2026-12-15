import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../models/emulator.dart';
import '../../models/game.dart';
import '../../services/search.dart';
import '../common/mac_controls.dart';

/// 左ペイン（ツリービュー）の絞り込み軸。
enum SourceDimension { all, emulator, genre, publisher }

/// ツリーで選択中のノード。`all` 以外は [value] に絞り込み値を保持する
/// （エミュレータは id、ジャンル / 発売元は表示文字列）。
class SourceSelection {
  const SourceSelection.all() : dimension = SourceDimension.all, value = null;

  const SourceSelection(this.dimension, this.value);

  final SourceDimension dimension;
  final String? value;

  @override
  bool operator ==(Object other) =>
      other is SourceSelection &&
      other.dimension == dimension &&
      other.value == value;

  @override
  int get hashCode => Object.hash(dimension, value);
}

/// iTunes の「ソース」に相当する左側のツリービュー（仕様書 §5.1）。
/// 「すべてのゲーム」の下に、エミュレータ / ジャンル / 発売元の
/// グループとその値を並べる。
class SourceListView extends StatefulWidget {
  const SourceListView({
    super.key,
    required this.emulators,
    required this.games,
    required this.selection,
    required this.onSelect,
  });

  final List<Emulator> emulators;
  final List<Game> games;
  final SourceSelection selection;
  final ValueChanged<SourceSelection> onSelect;

  @override
  State<SourceListView> createState() => _SourceListViewState();
}

class _SourceListViewState extends State<SourceListView> {
  /// 既定ではエミュレータだけを開いておく（従来の見た目を保つ）。
  final Set<SourceDimension> _expanded = {SourceDimension.emulator};

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final emulatorCounts = <String, int>{};
    final genreCounts = <String, int>{};
    final publisherCounts = <String, int>{};
    for (final game in widget.games) {
      emulatorCounts.update(
        game.emulatorId,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
      final genre = _groupOf(game.genre);
      if (genre != null) {
        genreCounts.update(genre, (value) => value + 1, ifAbsent: () => 1);
      }
      final publisher = _groupOf(game.publisher);
      if (publisher != null) {
        publisherCounts.update(
          publisher,
          (value) => value + 1,
          ifAbsent: () => 1,
        );
      }
    }

    final emulatorEntries = [
      for (final emulator in widget.emulators)
        if ((emulatorCounts[emulator.id] ?? 0) > 0)
          (
            label: emulator.name,
            count: emulatorCounts[emulator.id]!,
            id: emulator.id,
          ),
    ];

    return Container(
      color: CupertinoDynamicColor.resolve(
        CupertinoColors.secondarySystemBackground,
        context,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: MacSectionLabel(strings.librarySection),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              children: [
                _TreeRow(
                  label: strings.allGames,
                  icon: CupertinoIcons.square_grid_2x2,
                  count: widget.games.length,
                  selected: widget.selection.dimension == SourceDimension.all,
                  onTap: () => widget.onSelect(const SourceSelection.all()),
                ),
                _group(
                  dimension: SourceDimension.emulator,
                  label: strings.emulators,
                  icon: CupertinoIcons.game_controller,
                  count: emulatorEntries.fold(0, (sum, e) => sum + e.count),
                  children: [
                    for (final entry in emulatorEntries)
                      _leaf(
                        dimension: SourceDimension.emulator,
                        value: entry.id,
                        label: entry.label,
                        count: entry.count,
                      ),
                  ],
                ),
                _group(
                  dimension: SourceDimension.genre,
                  label: strings.genres,
                  icon: CupertinoIcons.tag,
                  count: genreCounts.values.fold(0, (sum, n) => sum + n),
                  children: _leaves(
                    SourceDimension.genre,
                    genreCounts,
                    strings.none,
                  ),
                ),
                _group(
                  dimension: SourceDimension.publisher,
                  label: strings.publishers,
                  icon: CupertinoIcons.briefcase,
                  count: publisherCounts.values.fold(0, (sum, n) => sum + n),
                  children: _leaves(
                    SourceDimension.publisher,
                    publisherCounts,
                    strings.none,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group({
    required SourceDimension dimension,
    required String label,
    required IconData icon,
    required int count,
    required List<Widget> children,
  }) {
    final expanded = _expanded.contains(dimension);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TreeRow(
          label: label,
          icon: icon,
          count: count,
          expanded: expanded,
          onTap: () => setState(() {
            if (!_expanded.remove(dimension)) _expanded.add(dimension);
          }),
        ),
        if (expanded) ...children,
      ],
    );
  }

  List<Widget> _leaves(
    SourceDimension dimension,
    Map<String, int> counts,
    String noneLabel,
  ) {
    final entries = counts.entries.toList()
      ..sort((a, b) => normalize(a.key).compareTo(normalize(b.key)));
    if (entries.isEmpty) {
      return [_TreeRow(label: noneLabel, depth: 1, muted: true)];
    }
    return [
      for (final entry in entries)
        _leaf(
          dimension: dimension,
          value: entry.key,
          label: entry.key,
          count: entry.value,
        ),
    ];
  }

  /// グループ直下の値の行。グループで種類は分かるのでアイコンは付けない
  /// （ラベルの位置はグループ行と揃える）。
  Widget _leaf({
    required SourceDimension dimension,
    required String value,
    required String label,
    required int count,
  }) {
    return _TreeRow(
      label: label,
      depth: 1,
      count: count,
      selected: widget.selection == SourceSelection(dimension, value),
      onTap: () => widget.onSelect(SourceSelection(dimension, value)),
    );
  }
}

/// グループ化用に前後空白を除いた値。空文字は「未設定」として扱わない。
String? _groupOf(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _TreeRow extends StatefulWidget {
  const _TreeRow({
    required this.label,
    this.icon,
    this.count,
    this.depth = 0,
    this.expanded,
    this.selected = false,
    this.muted = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final int? count;
  final int depth;
  final bool? expanded;
  final bool selected;
  final bool muted;
  final VoidCallback? onTap;

  @override
  State<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<_TreeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    final label = widget.selected
        ? CupertinoColors.white
        : widget.muted
        ? CupertinoDynamicColor.resolve(CupertinoColors.tertiaryLabel, context)
        : CupertinoDynamicColor.resolve(CupertinoColors.label, context);
    final secondary = widget.selected
        ? const Color(0xCCFFFFFF)
        : CupertinoDynamicColor.resolve(
            CupertinoColors.secondaryLabel,
            context,
          );
    final expanded = widget.expanded;

    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 24,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.only(left: 6 + widget.depth * 14, right: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? accent
                : _hovered && widget.onTap != null
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.systemFill,
                    context,
                  )
                : null,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 13,
                child: expanded == null
                    ? null
                    : Icon(
                        expanded
                            ? CupertinoIcons.chevron_down
                            : CupertinoIcons.chevron_right,
                        size: 10,
                        color: secondary,
                      ),
              ),
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 13, color: secondary),
                const SizedBox(width: 6),
              ],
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
              if (widget.count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '${widget.count}',
                  style: TextStyle(fontSize: 11, color: secondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
