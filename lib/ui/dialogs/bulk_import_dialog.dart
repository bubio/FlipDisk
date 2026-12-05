import 'package:material_ui/material_ui.dart';

import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/param_def.dart';
import '../../services/bulk_import.dart';
import '../../services/d88.dart';

/// フォルダドロップ時の一括取込ダイアログ（仕様書 §4.1.2）。
Future<void> showBulkImportDialog({
  required BuildContext context,
  required LibraryModel model,
  required String folderPath,
}) {
  return showDialog<void>(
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
    final candidates = _candidates;
    final emulators = widget.model.emulators;
    final result = _result;

    Widget content;
    if (result != null) {
      content = Text('登録 ${result.added} 件 / スキップ ${result.skipped} 件');
    } else if (candidates == null) {
      content = const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('bulkImportEmulatorDropdown'),
            initialValue: _emulatorId,
            decoration: const InputDecoration(labelText: 'Emulator'),
            items: [
              for (final emulator in emulators)
                DropdownMenuItem(
                  value: emulator.id,
                  child: Text(emulator.name),
                ),
            ],
            onChanged: _importing
                ? null
                : (value) => setState(() => _emulatorId = value),
          ),
          const SizedBox(height: 8),
          Text('検出件数: ${candidates.length} 件'),
          const SizedBox(height: 8),
          if (_importing) ...[
            LinearProgressIndicator(
              value: candidates.isEmpty
                  ? null
                  : _importProgress / candidates.length,
            ),
            const SizedBox(height: 4),
            Text('$_importProgress / ${candidates.length}'),
          ] else
            SizedBox(
              height: 240,
              child: candidates.isEmpty
                  ? const Center(child: Text('対象 ROM が見つかりませんでした'))
                  : ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (context, index) =>
                          Text(candidates[index].title),
                    ),
            ),
        ],
      );
    }

    return AlertDialog(
      title: const Text('フォルダ一括取込'),
      content: SizedBox(width: 480, child: content),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
          child: Text(result != null ? '閉じる' : 'キャンセル'),
        ),
        if (result == null)
          FilledButton(
            onPressed:
                (_importing ||
                    candidates == null ||
                    candidates.isEmpty ||
                    _emulatorId == null)
                ? null
                : _import,
            child: const Text('取込実行'),
          ),
      ],
    );
  }
}
