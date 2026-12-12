import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import 'library_model.dart';
import 'ui/browser/library_browser_view.dart';
import 'ui/common/mac_controls.dart';
import 'ui/dialogs/bulk_import_dialog.dart';
import 'ui/dialogs/game_dialog.dart';
import 'ui/settings/settings_dialog.dart';

void main() {
  runApp(const FlipDiskApp());
}

class FlipDiskApp extends StatelessWidget {
  const FlipDiskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const CupertinoApp(
      title: 'FlipDisk',
      debugShowCheckedModeBanner: false,
      home: HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final Future<LibraryModel> _modelFuture;

  @override
  void initState() {
    super.initState();
    _modelFuture = LibraryModel.load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LibraryModel>(
      future: _modelFuture,
      builder: (context, snapshot) {
        final model = snapshot.data;
        if (model == null) {
          return const CupertinoPageScaffold(
            child: Center(child: CupertinoActivityIndicator()),
          );
        }
        return _LibraryView(model: model);
      },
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
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // 選択位置は終了時にまとめて保存する。
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        await widget.model.persistNow();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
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

  Future<void> _handleDrop(DropDoneDetails details) async {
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
      if (!mounted) return;
      await showGameDialog(
        context: context,
        model: widget.model,
        initialRomPath: path,
        initialTitle: _basenameWithoutExtension(path),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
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
                icon: CupertinoIcons.settings,
                semanticLabel: '設定',
                onPressed: () =>
                    showSettingsDialog(context: context, model: model),
              ),
              MacIconButton(
                icon: CupertinoIcons.add,
                semanticLabel: 'ゲームを追加',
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
                        'ROM ファイルをドラッグ&ドロップして登録してください',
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
