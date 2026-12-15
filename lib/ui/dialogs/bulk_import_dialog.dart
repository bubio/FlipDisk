import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/param_def.dart';
import '../../services/bulk_import.dart';
import '../../services/d88.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

/// フォルダドロップ時の一括取込ダイアログ（仕様書 §4.1.2）。
Future<void> showBulkImportDialog({
  required BuildContext context,
  required LibraryModel model,
  required String folderPath,
}) {
  return showMacDialog<void>(
    context: context,
    builder: (context) =>
        _BulkImportDialog(model: model, folderPath: folderPath),
  );
}

class _BulkImportDialog extends StatefulWidget {
  const _BulkImportDialog({required this.model, required this.folderPath});

  final LibraryModel model;
  final String folderPath;

  @override
  State<_BulkImportDialog> createState() => _BulkImportDialogState();
}

class _BulkImportDialogState extends State<_BulkImportDialog> {
  List<BulkImportCandidate>? _candidates;
  String? _emulatorId;
  bool _importing = false;
  int _importProgress = 0;
  ({int added, int skipped})? _result;

  @override
  void initState() {
    super.initState();
    final emulators = widget.model.emulators;
    _emulatorId = emulators.isNotEmpty ? emulators.first.id : null;
    _scan();
  }

  Future<void> _scan() async {
    final candidates = await scanFolderForImport(widget.folderPath);
    if (!mounted) return;
    setState(() => _candidates = candidates);
  }

  /// bank 型 paramDefs があり ROM が D88 なら Phase 10 の解析結果からバンク
  /// 番号を自動設定する（Phase 11 のゲーム登録ダイアログと同じ規則）。
  /// その他のパラメータは params に含めない（展開時に defaultValue へ
  /// フォールバックする。仕様書 §7.3 / 開発計画書 §2 注意点 13）。
  Future<Map<String, String>> _buildInitialParams(
    Emulator emulator,
    String romPath,
  ) async {
    final params = <String, String>{};
    if (!romPath.toLowerCase().endsWith('.d88')) return params;
    final bankDefs = emulator.paramDefs.where((d) => d.type == ParamType.bank);
    if (bankDefs.isEmpty) return params;
    final banks = await readD88Banks(romPath);
    if (banks == null) return params;
    var bankIndex = 0;
    for (final def in bankDefs) {
      if (bankIndex < banks.length) {
        params[def.key] = banks[bankIndex].number.toString();
      }
      bankIndex++;
    }
    return params;
  }

  Future<void> _import() async {
    final candidates = _candidates;
    final emulatorId = _emulatorId;
    if (candidates == null || emulatorId == null) return;
    final emulator = widget.model.emulatorById(emulatorId);
    if (emulator == null) return;

    setState(() {
      _importing = true;
      _importProgress = 0;
    });

    final entries =
        <({String title, String romPath, Map<String, String> params})>[];
    for (final candidate in candidates) {
      final params = await _buildInitialParams(emulator, candidate.romPath);
      entries.add((
        title: candidate.title,
        romPath: candidate.romPath,
        params: params,
      ));
      _importProgress++;
      // 1,100 本規模でも UI が固まらないよう、適宜イベントループへ制御を返す。
      if (_importProgress % 10 == 0) {
        setState(() {});
        await Future<void>.delayed(Duration.zero);
      }
    }

    final result = await widget.model.addGames(
      emulatorId: emulatorId,
      entries: entries,
    );
    if (!mounted) return;
    setState(() {
      _importing = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final candidates = _candidates;
    final emulators = widget.model.emulators;
    final result = _result;

    Widget content;
    if (result != null) {
      content = Text(
        strings.importResult(result.added, result.skipped),
        style: macBodyStyle(context),
      );
    } else if (candidates == null) {
      content = const SizedBox(
        height: 80,
        child: Center(child: CupertinoActivityIndicator()),
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MacPopupButton<String>(
            key: const Key('bulkImportEmulatorDropdown'),
            label: strings.emulatorField,
            value: _emulatorId ?? '',
            enabled: !_importing && emulators.isNotEmpty,
            items: [
              for (final emulator in emulators)
                MacPopupOption(emulator.id, emulator.name),
            ],
            onChanged: (value) => setState(() => _emulatorId = value),
          ),
          const SizedBox(height: 10),
          Text(
            strings.detectedCount(candidates.length),
            style: macBodyStyle(context),
          ),
          const SizedBox(height: 8),
          if (_importing) ...[
            MacProgressBar(
              value: candidates.isEmpty
                  ? null
                  : _importProgress / candidates.length,
            ),
            const SizedBox(height: 6),
            Text(
              '$_importProgress / ${candidates.length}',
              style: macCaptionStyle(context),
            ),
          ] else
            SizedBox(
              height: 240,
              child: candidates.isEmpty
                  ? Center(
                      child: Text(
                        strings.noTargetRoms,
                        style: TextStyle(
                          fontSize: 13,
                          color: CupertinoDynamicColor.resolve(
                            CupertinoColors.secondaryLabel,
                            context,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          candidates[index].title,
                          style: macBodyStyle(context),
                        ),
                      ),
                    ),
            ),
        ],
      );
    }

    return MacDialog(
      title: strings.folderImport,
      width: 500,
      actions: [
        const Spacer(),
        MacButton(
          label: result != null ? strings.close : strings.cancel,
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
        ),
        if (result == null) ...[
          const SizedBox(width: 4),
          MacButton(
            label: strings.runImport,
            style: MacButtonStyle.primary,
            onPressed:
                (_importing ||
                    candidates == null ||
                    candidates.isEmpty ||
                    _emulatorId == null)
                ? null
                : _import,
          ),
        ],
      ],
      child: content,
    );
  }
}
