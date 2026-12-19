import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import 'i18n/app_strings.dart';
import 'library_model.dart';
import 'services/package_import.dart';
import 'services/window_state.dart';
import 'ui/browser/library_browser_view.dart';
import 'ui/common/mac_controls.dart';
import 'ui/dialogs/bulk_import_dialog.dart';
import 'ui/dialogs/export_dialog.dart';
import 'ui/dialogs/game_dialog.dart';
import 'ui/dialogs/import_dialog.dart';
import 'ui/settings/settings_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ウィンドウ枠を復元してから最初のフレームを描く（既定サイズで一瞬
  // 表示されてから動くのを避ける）。
  final model = await LibraryModel.load();
  restoreWindowState(model);
  runApp(FlipDiskApp(model: model));
}

class FlipDiskApp extends StatelessWidget {
  const FlipDiskApp({super.key, required this.model});

  final LibraryModel model;

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      title: 'FlipDisk',
      debugShowCheckedModeBanner: false,
      // Navigator の外側に辞書を配る（ダイアログからも同じ言語を参照できる）。
      builder: (context, child) => ListenableBuilder(
        listenable: model,
        builder: (context, _) => CupertinoTheme(
          // ライト / ダークを選んだときはシステム設定より優先する（system は
          // brightness を null にしてプラットフォームへ委ねる）。
          data: CupertinoThemeData(brightness: model.themeMode.brightness),
          child: AppStringsScope(
            strings: AppStrings(model.language),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: _LibraryView(model: model),
    );
  }
}

class _LibraryView extends StatefulWidget {
  const _LibraryView({required this.model});

  final LibraryModel model;

  @override
  State<_LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<_LibraryView> {
  static const _imageExtensions = {'png', 'jpg', 'jpeg', 'webp'};

  late final AppLifecycleListener _lifecycleListener;
  WindowStatePersistence? _windowPersistence;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _windowPersistence = WindowStatePersistence.attach(widget.model);
    // 選択位置とウィンドウ状態は終了時にまとめて保存する。
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        await widget.model.persistNow();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _windowPersistence?.dispose();
    _lifecycleListener.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// ツールバーの検索欄と、ブラウザ側の文字タイプ入力を同じ状態へ集約する。
  void _handleSearchChanged(String value) {
    if (_searchController.text != value) {
      _searchController.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    if (value == _searchQuery) return;
    setState(() => _searchQuery = value);
  }

  Future<void> _importPackages() {
    return showImportDialogFromPicker(context: context, model: widget.model);
  }

  Future<void> _exportSelection() {
    return showExportDialog(
      context: context,
      model: widget.model,
      games: widget.model.selectedGames,
    );
  }

  Future<void> _handleDrop(DropDoneDetails details) async {
    final packagePaths = <String>[];
    for (final file in details.files) {
      final path = file.path;
      // desktop_drop はフォルダも files に入れて渡してくるため、拡張子だけで
      // 判定せず isDirectory で分岐する（→ 開発計画書 §2 注意点 14）。
      if (await FileSystemEntity.isDirectory(path)) {
        if (!mounted) return;
        await showBulkImportDialog(
          context: context,
          model: widget.model,
          folderPath: path,
        );
        continue;
      }
      final extension = _extensionOf(path);
      if (_imageExtensions.contains(extension)) {
        final selectedId = widget.model.selectedGameId;
        if (selectedId != null) {
          await widget.model.setCoverImage(selectedId, path);
        }
        continue;
      }
      if (extension == 'zip' && await isGamePackageFile(path)) {
        packagePaths.add(path);
        continue;
      }
      if (!mounted) return;
      await showGameDialog(
        context: context,
        model: widget.model,
        initialRomPath: path,
        initialTitle: _basenameWithoutExtension(path),
      );
    }
    if (packagePaths.isNotEmpty && mounted) {
      await showImportDialog(
        context: context,
        model: widget.model,
        packagePaths: packagePaths,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final strings = AppStrings.of(context);
    return CupertinoPageScaffold(
      child: Column(
        children: [
          MacToolbar(
            title: 'FlipDisk',
            center: MacSearchField(
              controller: _searchController,
              onChanged: _handleSearchChanged,
            ),
            actions: [
              MacIconButton(
                icon: CupertinoIcons.square_arrow_down,
                semanticLabel: strings.importGames,
                onPressed: _importPackages,
              ),
              MacIconButton(
                icon: CupertinoIcons.share,
                semanticLabel: strings.exportGames,
                onPressed: _exportSelection,
              ),
              MacIconButton(
                icon: CupertinoIcons.settings,
                semanticLabel: strings.settingsSemantic,
                onPressed: () =>
                    showSettingsDialog(context: context, model: model),
              ),
              MacIconButton(
                icon: CupertinoIcons.add,
                semanticLabel: strings.addGameSemantic,
                onPressed: () => showGameDialog(context: context, model: model),
              ),
            ],
          ),
          Expanded(
            child: DropTarget(
              onDragDone: _handleDrop,
              child: ListenableBuilder(
                listenable: model,
                builder: (context, _) {
                  if (model.games.isEmpty) {
                    return Center(
                      child: Text(
                        strings.emptyLibraryHint,
                        style: TextStyle(
                          fontSize: 13,
                          color: CupertinoDynamicColor.resolve(
                            CupertinoColors.secondaryLabel,
                            context,
                          ),
                        ),
                      ),
                    );
                  }
                  return LibraryBrowserView(
                    model: model,
                    searchQuery: _searchQuery,
                    onSearchChanged: _handleSearchChanged,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _extensionOf(String path) {
  final dotIndex = path.lastIndexOf('.');
  if (dotIndex == -1) return '';
  return path.substring(dotIndex + 1).toLowerCase();
}

String _basenameWithoutExtension(String path) {
  final base = path.replaceAll('\\', '/').split('/').last;
  final dotIndex = base.lastIndexOf('.');
  if (dotIndex <= 0) return base;
  return base.substring(0, dotIndex);
}
