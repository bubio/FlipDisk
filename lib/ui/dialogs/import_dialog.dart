import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../services/package_import.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

/// インポートするパッケージファイルを選ぶ処理。テストでは差し替える。
typedef PackagePicker = Future<List<String>> Function();

Future<List<String>> pickGamePackages() async {
  final files = await openFiles(
    acceptedTypeGroups: [
      XTypeGroup(label: 'ZIP', extensions: const ['zip']),
    ],
  );
  return files.map((file) => file.path).toList();
}

/// ファイル選択ダイアログからパッケージを選び、インポート画面を開く。
Future<void> showImportDialogFromPicker({
  required BuildContext context,
  required LibraryModel model,
  PackagePicker? pickPackages,
}) async {
  final paths = await (pickPackages ?? pickGamePackages)();
  if (paths.isEmpty || !context.mounted) return;
  await showImportDialog(context: context, model: model, packagePaths: paths);
}

/// 選択済みのパッケージ [packagePaths] をインポートするダイアログを開く。
/// エミュレータを選んでから、進捗と結果を表示する。
Future<void> showImportDialog({
  required BuildContext context,
  required LibraryModel model,
  required List<String> packagePaths,
}) {
  if (packagePaths.isEmpty) return Future.value();
  return showMacDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ImportDialog(
      model: model,
      packagePaths: List<String>.of(packagePaths),
    ),
  );
}

class _ImportFailure {
  const _ImportFailure(this.packagePath, this.reason, this.path);

  final String packagePath;
  final PackageImportFailureReason reason;
  final String? path;
}

class _ImportResult {
  const _ImportResult(this.succeededTitles, this.failures);

  final List<String> succeededTitles;
  final List<_ImportFailure> failures;
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.model, required this.packagePaths});

  final LibraryModel model;
  final List<String> packagePaths;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  String? _emulatorId;
  bool _running = false;
  int _progress = 0;
  late final int _total = widget.packagePaths.length;
  _ImportResult? _result;

  @override
  void initState() {
    super.initState();
    final emulators = widget.model.emulators;
    _emulatorId = emulators.isNotEmpty ? emulators.first.id : null;
  }

  Future<void> _start() async {
    if (_running) return;
    final emulatorId = _emulatorId;
    final emulator = emulatorId == null
        ? null
        : widget.model.emulatorById(emulatorId);
    if (emulator == null) return;

    setState(() {
      _running = true;
      _progress = 0;
    });

    final succeeded = <String>[];
    final failures = <_ImportFailure>[];
    for (final packagePath in widget.packagePaths) {
      if (widget.model.findGameByRomPath(packagePath) != null) {
        failures.add(
          _ImportFailure(
            packagePath,
            PackageImportFailureReason.alreadyRegistered,
            null,
          ),
        );
        if (!mounted) return;
        setState(() => _progress++);
        continue;
      }
      String? coverImage;
      try {
        final package = await readGamePackage(packagePath);
        coverImage = await savePackageCover(
          package: package,
          coversDirectory: widget.model.paths.coversDir,
        );
        final params = buildImportParams(package: package, emulator: emulator);
        // ゲーム本体はパッケージの ZIP をそのまま登録する（コピーしない）。
        await widget.model.addGame(
          title: package.metadata.title,
          romPath: packagePath,
          emulatorId: emulator.id,
          params: params,
          publisher: package.metadata.maker,
          genre: package.metadata.genre,
          releaseYear: package.metadata.releaseYear,
          releaseMonth: package.metadata.releaseMonth,
          overview: package.metadata.description,
          lastPlayedAt: package.metadata.lastPlayedAt,
          coverImage: coverImage,
        );
        succeeded.add(package.metadata.title);
      } on DuplicateRomPathException {
        await discardPackageCover(
          coverImage: coverImage,
          coversDirectory: widget.model.paths.coversDir,
        );
        failures.add(
          _ImportFailure(
            packagePath,
            PackageImportFailureReason.alreadyRegistered,
            null,
          ),
        );
      } on PackageImportException catch (error) {
        await discardPackageCover(
          coverImage: coverImage,
          coversDirectory: widget.model.paths.coversDir,
        );
        failures.add(_ImportFailure(packagePath, error.reason, error.path));
      } catch (_) {
        await discardPackageCover(
          coverImage: coverImage,
          coversDirectory: widget.model.paths.coversDir,
        );
        failures.add(
          _ImportFailure(
            packagePath,
            PackageImportFailureReason.outputWriteFailed,
            packagePath,
          ),
        );
      }
      if (!mounted) return;
      setState(() => _progress++);
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = _ImportResult(succeeded, failures);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final result = _result;
    return MacDialog(
      title: strings.importTitle,
      width: 520,
      actions: result != null
          ? [
              const Spacer(),
              MacButton(
                label: strings.importDone,
                style: MacButtonStyle.primary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : _running
          ? const []
          : [
              const Spacer(),
              MacButton(
                label: strings.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 4),
              MacButton(
                label: strings.importGames,
                style: MacButtonStyle.primary,
                onPressed: _emulatorId == null ? null : _start,
              ),
            ],
      child: result != null
          ? _buildResult(result, strings)
          : _running
          ? _buildProgress(strings)
          : _buildSetup(strings),
    );
  }

  Widget _buildSetup(AppStrings strings) {
    final emulators = widget.model.emulators;
    if (emulators.isEmpty) {
      return Text(strings.importNoEmulators, style: macBodyStyle(context));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MacPopupButton<String>(
          key: const Key('importEmulatorDropdown'),
          label: strings.emulatorField,
          value: _emulatorId ?? '',
          items: [
            for (final emulator in emulators)
              MacPopupOption(emulator.id, emulator.name),
          ],
          onChanged: (value) => setState(() => _emulatorId = value),
        ),
        const SizedBox(height: 12),
        Text(strings.importPackageCount(_total), style: macBodyStyle(context)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.packagePaths.length,
            itemBuilder: (context, index) {
              final path = widget.packagePaths[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.doc,
                      size: 13,
                      color: CupertinoDynamicColor.resolve(
                        CupertinoColors.secondaryLabel,
                        context,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _baseName(path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: macBodyStyle(context),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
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
          strings.importProgress(_progress, _total),
          style: macCaptionStyle(context),
        ),
      ],
    );
  }

  Widget _buildResult(_ImportResult result, AppStrings strings) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          strings.importPackageResult(
            result.succeededTitles.length,
            result.failures.length,
          ),
          style: macBodyStyle(context),
        ),
        if (result.failures.isNotEmpty) ...[
          const SizedBox(height: 14),
          const MacDivider(),
          const SizedBox(height: 8),
          MacSectionLabel(strings.importFailureTitle),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: result.failures.length,
              itemBuilder: (context, index) {
                final failure = result.failures[index];
                final detail = failure.path;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_baseName(failure.packagePath)}: '
                        '${_failureReason(strings, failure.reason)}',
                        style: macBodyStyle(context),
                      ),
                      if (detail != null &&
                          detail.isNotEmpty &&
                          detail != failure.packagePath)
                        Text(
                          detail,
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

String _failureReason(AppStrings strings, PackageImportFailureReason reason) {
  return switch (reason) {
    PackageImportFailureReason.fileNotFound =>
      strings.importFailureFileNotFound,
    PackageImportFailureReason.invalidZip => strings.importFailureInvalidZip,
    PackageImportFailureReason.missingMeta => strings.importFailureMissingMeta,
    PackageImportFailureReason.invalidMeta => strings.importFailureInvalidMeta,
    PackageImportFailureReason.unsupportedSchemaVersion =>
      strings.importFailureUnsupportedSchemaVersion,
    PackageImportFailureReason.invalidPath => strings.importFailureInvalidPath,
    PackageImportFailureReason.missingGameFile =>
      strings.importFailureMissingGameFile,
    PackageImportFailureReason.unexpectedFile =>
      strings.importFailureUnexpectedFile,
    PackageImportFailureReason.missingCover =>
      strings.importFailureMissingCover,
    PackageImportFailureReason.invalidD88 => strings.importFailureInvalidD88,
    PackageImportFailureReason.outputWriteFailed =>
      strings.importFailureWriteFailed,
    PackageImportFailureReason.alreadyRegistered =>
      strings.importFailureAlreadyRegistered,
  };
}

String _baseName(String path) => path.split(RegExp(r'[/\\]')).last;
