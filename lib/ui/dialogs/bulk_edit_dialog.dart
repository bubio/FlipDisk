import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/game.dart';
import '../../models/param_def.dart';
import '../../services/bulk_edit.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

/// 選択中の複数ゲーム [games] の共通項目を一括編集する。
/// 項目ごとにチェックを入れたものだけを書き換える。対象はエミュレータ・
/// 発売元・ジャンル・発売年月・choice/text 型の起動パラメータだけで、
/// ゲーム固有のタイトル・ROM パス・カバー・概要・bank は含めない。
/// 保存を押すと進捗ダイアログ（キャンセル可）で書き換える。
Future<void> showBulkEditDialog({
  required BuildContext context,
  required LibraryModel model,
  required List<Game> games,
}) async {
  if (games.length < 2) return;
  final targets = List<Game>.of(games);
  final edit = await showMacDialog<GameBulkEdit>(
    context: context,
    builder: (context) => _BulkEditForm(model: model, games: targets),
  );
  if (edit == null || edit.isEmpty || !context.mounted) return;
  await showMacDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _BulkEditProgress(model: model, games: targets, edit: edit),
  );
}

/// [values] が全て同じならその値、違えば（空なら）null。
T? _common<T>(Iterable<T> values) {
  final iterator = values.iterator;
  if (!iterator.moveNext()) return null;
  final first = iterator.current;
  while (iterator.moveNext()) {
    if (iterator.current != first) return null;
  }
  return first;
}

class _BulkEditForm extends StatefulWidget {
  const _BulkEditForm({required this.model, required this.games});

  final LibraryModel model;
  final List<Game> games;

  @override
  State<_BulkEditForm> createState() => _BulkEditFormState();
}

class _BulkEditFormState extends State<_BulkEditForm> {
  late final String? _commonEmulatorId = _common(
    widget.games.map((g) => g.emulatorId),
  );

  bool _applyEmulator = false;
  late String? _emulatorId =
      _commonEmulatorId ??
      (widget.model.emulators.isEmpty ? null : widget.model.emulators.first.id);

  bool _applyPublisher = false;
  bool _applyGenre = false;
  bool _applyYear = false;
  bool _applyMonth = false;
  late final TextEditingController _publisher = TextEditingController(
    text: _common(widget.games.map((g) => g.publisher ?? '')) ?? '',
  );
  late final TextEditingController _genre = TextEditingController(
    text: _common(widget.games.map((g) => g.genre ?? '')) ?? '',
  );
  late final TextEditingController _year = TextEditingController(
    text:
        _common(widget.games.map((g) => g.releaseYear?.toString() ?? '')) ?? '',
  );
  late final TextEditingController _month = TextEditingController(
    text:
        _common(widget.games.map((g) => g.releaseMonth?.toString() ?? '')) ??
        '',
  );

  /// 起動パラメータ。キーは `エミュレータ ID:パラメータ key`。
  final Set<String> _applyParams = {};
  final Map<String, String> _paramValues = {};

  @override
  void dispose() {
    _publisher.dispose();
    _genre.dispose();
    _year.dispose();
    _month.dispose();
    super.dispose();
  }

  /// 適用後のエミュレータ。エミュレータを変えないときは全員共通のもの
  /// （バラバラなら null で、起動パラメータは編集できない）。
  Emulator? get _targetEmulator {
    final id = _applyEmulator ? _emulatorId : _commonEmulatorId;
    return id == null ? null : widget.model.emulatorById(id);
  }

  String _paramInitial(Emulator emulator, ParamDef def) {
    if (emulator.id == _commonEmulatorId) {
      final common = _common(
        widget.games.map((g) => g.params[def.key] ?? def.defaultValue),
      );
      if (common != null) return common;
    }
    return def.defaultValue;
  }

  bool get _hasChange =>
      _applyEmulator ||
      _applyPublisher ||
      _applyGenre ||
      _applyYear ||
      _applyMonth ||
      _applyParams.isNotEmpty;

  void _save() {
    String? textOrNull(String v) => v.trim().isEmpty ? null : v.trim();
    final emulator = _targetEmulator;
    final params = <String, String>{};
    if (emulator != null) {
      for (final def in emulator.paramDefs) {
        final id = '${emulator.id}:${def.key}';
        if (def.type == ParamType.bank || !_applyParams.contains(id)) continue;
        params[def.key] = _paramValues[id] ?? _paramInitial(emulator, def);
      }
    }
    Navigator.of(context).pop(
      GameBulkEdit(
        emulatorId: _applyEmulator ? _emulatorId : null,
        publisher: _applyPublisher
            ? (value: textOrNull(_publisher.text))
            : null,
        genre: _applyGenre ? (value: textOrNull(_genre.text)) : null,
        releaseYear: _applyYear
            ? (value: int.tryParse(_year.text.trim()))
            : null,
        releaseMonth: _applyMonth
            ? (value: int.tryParse(_month.text.trim()))
            : null,
        params: params,
      ),
    );
  }

  /// 左にチェックボックスを置いた 1 行。チェックが外れている間は [field] を
  /// 無効にして、変更しないことを示す。
  Widget _row({
    required bool checked,
    required ValueChanged<bool> onChecked,
    required Widget field,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 2),
            child: CupertinoCheckbox(
              value: checked,
              onChanged: (v) => onChecked(v ?? false),
            ),
          ),
          Expanded(child: field),
        ],
      ),
    );
  }

  Widget _textRow({
    required Key key,
    required String label,
    required TextEditingController controller,
    required bool checked,
    required ValueChanged<bool> onChecked,
    required AppStrings strings,
    TextInputType? keyboardType,
  }) {
    final mixed = controller.text.isEmpty && !checked;
    return _row(
      checked: checked,
      onChecked: onChecked,
      field: MacTextField(
        key: key,
        label: label,
        controller: controller,
        enabled: checked,
        keyboardType: keyboardType,
        placeholder: mixed ? strings.bulkEditMixedValues : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final emulators = widget.model.emulators;
    final target = _targetEmulator;
    final paramDefs =
        target?.paramDefs.where((d) => d.type != ParamType.bank).toList() ??
        const <ParamDef>[];
    return MacDialog(
      title: strings.bulkEditTitle(widget.games.length),
      width: 440,
      actions: [
        const Spacer(),
        MacButton(
          label: strings.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 4),
        MacButton(
          label: strings.save,
          style: MacButtonStyle.primary,
          onPressed: _hasChange ? _save : null,
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                strings.bulkEditHint,
                style: macCaptionStyle(context),
              ),
            ),
            _row(
              checked: _applyEmulator,
              onChecked: (v) => setState(() => _applyEmulator = v),
              field: MacPopupButton<String>(
                key: const Key('bulkEmulatorDropdown'),
                label: strings.emulatorField,
                value: _emulatorId ?? '',
                enabled: _applyEmulator && emulators.isNotEmpty,
                items: [
                  for (final emulator in emulators)
                    MacPopupOption(emulator.id, emulator.name),
                ],
                onChanged: (value) => setState(() => _emulatorId = value),
              ),
            ),
            _textRow(
              key: const Key('bulkPublisherField'),
              label: strings.publisherField,
              controller: _publisher,
              checked: _applyPublisher,
              onChecked: (v) => setState(() => _applyPublisher = v),
              strings: strings,
            ),
            _textRow(
              key: const Key('bulkGenreField'),
              label: strings.genreField,
              controller: _genre,
              checked: _applyGenre,
              onChecked: (v) => setState(() => _applyGenre = v),
              strings: strings,
            ),
            _textRow(
              key: const Key('bulkReleaseYearField'),
              label: strings.releaseYearField,
              controller: _year,
              checked: _applyYear,
              onChecked: (v) => setState(() => _applyYear = v),
              strings: strings,
              keyboardType: TextInputType.number,
            ),
            _textRow(
              key: const Key('bulkReleaseMonthField'),
              label: strings.releaseMonthField,
              controller: _month,
              checked: _applyMonth,
              onChecked: (v) => setState(() => _applyMonth = v),
              strings: strings,
              keyboardType: TextInputType.number,
            ),
            if (target != null && paramDefs.isNotEmpty) ...[
              const SizedBox(height: 4),
              MacSectionLabel(strings.launchParamsSection),
              for (final def in paramDefs) _buildParamRow(target, def, strings),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildParamRow(Emulator emulator, ParamDef def, AppStrings strings) {
    final id = '${emulator.id}:${def.key}';
    final checked = _applyParams.contains(id);
    final value = _paramValues[id] ?? _paramInitial(emulator, def);
    void setChecked(bool v) => setState(() {
      v ? _applyParams.add(id) : _applyParams.remove(id);
    });
    if (def.type == ParamType.choice) {
      final options = [...def.choices, if (!def.choices.contains(value)) value];
      return _row(
        checked: checked,
        onChecked: setChecked,
        field: MacPopupButton<String>(
          key: ValueKey('bulkParam_$id'),
          label: def.label,
          value: value,
          enabled: checked,
          items: [for (final c in options) MacPopupOption(c, c)],
          onChanged: (v) => setState(() => _paramValues[id] = v),
        ),
      );
    }
    return _row(
      checked: checked,
      onChecked: setChecked,
      field: MacTextField(
        key: ValueKey('bulkParam_$id'),
        label: def.label,
        initialValue: value,
        enabled: checked,
        onChanged: (v) => _paramValues[id] = v,
      ),
    );
  }
}

/// 一括編集の進捗ダイアログ。1 件ずつ書き換え、キャンセルされたら次の 1 件に
/// 取りかかる前に止める。書き換え済みの分は、止めたときも保存する。
class _BulkEditProgress extends StatefulWidget {
  const _BulkEditProgress({
    required this.model,
    required this.games,
    required this.edit,
  });

  final LibraryModel model;
  final List<Game> games;
  final GameBulkEdit edit;

  @override
  State<_BulkEditProgress> createState() => _BulkEditProgressState();
}

class _BulkEditProgressState extends State<_BulkEditProgress> {
  int _done = 0;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
  }

  Future<void> _run() async {
    final emulatorId = widget.edit.emulatorId;
    final emulator = emulatorId == null
        ? null
        : widget.model.emulatorById(emulatorId);
    final processed = <Game>[];
    for (final game in widget.games) {
      if (_cancelled) break;
      await applyBulkEdit(game, widget.edit, emulator);
      processed.add(game);
      if (!mounted) break;
      setState(() => _done++);
      // 画面を更新する機会を空ける（D88 を読まない編集は即座に終わるため）。
      await Future<void>.delayed(Duration.zero);
    }
    await widget.model.updateGames(processed);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final total = widget.games.length;
    return MacDialog(
      title: strings.bulkEditing,
      width: 420,
      actions: [
        const Spacer(),
        MacButton(
          label: strings.cancel,
          onPressed: _cancelled
              ? null
              : () => setState(() => _cancelled = true),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MacProgressBar(value: total == 0 ? null : _done / total),
          const SizedBox(height: 6),
          Text(
            strings.exportProgress(_done, total),
            style: macCaptionStyle(context),
          ),
        ],
      ),
    );
  }
}
