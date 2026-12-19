import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/game.dart';
import '../../services/package_export.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

/// エクスポート先フォルダを選ぶ処理。テストでは差し替える。
typedef ExportDirectoryPicker = Future<String?> Function();

/// 選択済みの [games] をゲームパッケージとして書き出す。
/// 保存先を選んでから、進捗と結果だけを表示するダイアログを開く。
/// [destinationDirectory] を渡した場合はフォルダ選択を省略する（テスト用）。
Future<void> showExportDialog({
  required BuildContext context,
  required LibraryModel model,
  required List<Game> games,
  ExportDirectoryPicker? pickDirectory,
  String? destinationDirectory,
}) async {
  if (games.isEmpty) return;
  final destination =
      destinationDirectory ?? await (pickDirectory ?? getDirectoryPath)();
  if (destination == null || !context.mounted) return;
  await showMacDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ExportDialog(
      model: model,
      games: List<Game>.of(games),
      destination: destination,
    ),
  );
}

class _ExportFailure {
  const _ExportFailure(this.game, this.reason, this.path);

  final Game game;
  final PackageExportFailureReason reason;
  final String? path;
}

class _ExportResult {
  const _ExportResult(this.destination, this.exportedPaths, this.failures);

  final String destination;
  final List<String> exportedPaths;
  final List<_ExportFailure> failures;
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({
    required this.model,
    required this.games,
    required this.destination,
  });

  final LibraryModel model;
  final List<Game> games;
  final String destination;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  int _progress = 0;
  late final int _total = widget.games.length;
  _ExportResult? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_runExport());
    });
  }

  Future<void> _runExport() async {
    final exported = <String>[];
    final failures = <_ExportFailure>[];
    for (final game in widget.games) {
      try {
        final path = await exportGamePackage(
          game: game,
          emulator: widget.model.emulatorById(game.emulatorId),
          coversDir: widget.model.paths.coversDir,
          outputDirectory: widget.destination,
        );
        exported.add(path);
      } on PackageExportException catch (error) {
        failures.add(_ExportFailure(game, error.reason, error.path));
      } catch (_) {
        failures.add(
          _ExportFailure(
            game,
            PackageExportFailureReason.outputWriteFailed,
            game.romPath,
          ),
        );
      }
      if (!mounted) return;
      setState(() => _progress++);
    }
    if (!mounted) return;
    setState(() {
      _result = _ExportResult(widget.destination, exported, failures);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final result = _result;
    return MacDialog(
      title: strings.exportTitle,
      width: 520,
      actions: result != null
          ? [
              const Spacer(),
              MacButton(
                label: strings.exportDone,
                style: MacButtonStyle.primary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : const [],
      child: result != null
          ? _buildResult(result, strings)
          : _buildProgress(strings),
    );
  }

  Widget _buildProgress(AppStrings strings) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MacProgressBar(value: _total == 0 ? null : _progress / _total),
        const SizedBox(height: 6),
        Text(
          strings.exportProgress(_progress, _total),
          style: macCaptionStyle(context),
        ),
      ],
    );
  }

  Widget _buildResult(_ExportResult result, AppStrings strings) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          strings.exportResult(
            result.exportedPaths.length,
            result.failures.length,
          ),
          style: macBodyStyle(context),
        ),
        const SizedBox(height: 6),
        Text(
          result.destination,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: macCaptionStyle(context),
        ),
        if (result.failures.isNotEmpty) ...[
          const SizedBox(height: 14),
          const MacDivider(),
          const SizedBox(height: 8),
          MacSectionLabel(strings.exportFailureTitle),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: result.failures.length,
              itemBuilder: (context, index) {
                final failure = result.failures[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${failure.game.title}: '
                        '${_failureReason(strings, failure.reason)}',
                        style: macBodyStyle(context),
                      ),
                      if (failure.path != null)
                        Text(
                          failure.path!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: macCaptionStyle(context),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

String _failureReason(AppStrings strings, PackageExportFailureReason reason) {
  return switch (reason) {
    PackageExportFailureReason.romNotFound => strings.exportFailureRomNotFound,
    PackageExportFailureReason.invalidD88 => strings.exportFailureInvalidD88,
    PackageExportFailureReason.emptyPlaylist =>
      strings.exportFailureEmptyPlaylist,
    PackageExportFailureReason.playlistEntryUnsupported =>
      strings.exportFailurePlaylistEntryUnsupported,
    PackageExportFailureReason.outputWriteFailed =>
      strings.exportFailureWriteFailed,
  };
}
