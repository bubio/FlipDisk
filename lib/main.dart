import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import 'library_model.dart';
import 'ui/dialogs/bulk_import_dialog.dart';
import 'ui/dialogs/game_dialog.dart';
import 'ui/settings/settings_dialog.dart';
import 'ui/shelf/shelf_view.dart';

void main() {
  runApp(const FlipDiskApp());
}

class FlipDiskApp extends StatelessWidget {
  const FlipDiskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlipDisk',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomePage(),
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
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('FlipDisk'),
        actions: [
          IconButton(
            tooltip: '設定',
            icon: const Icon(Icons.settings),
            onPressed: () => showSettingsDialog(context: context, model: model),
          ),
          IconButton(
            tooltip: 'ゲームを追加',
            icon: const Icon(Icons.add),
            onPressed: () => showGameDialog(context: context, model: model),
          ),
        ],
      ),
      body: DropTarget(
        onDragDone: _handleDrop,
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) {
            if (model.games.isEmpty) {
              return const Center(child: Text('ROM ファイルをドラッグ&ドロップして登録してください'));
            }
            return ShelfView(model: model);
          },
        ),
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
