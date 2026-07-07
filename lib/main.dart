import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import 'library_model.dart';
import 'models/game.dart';
import 'ui/dialogs/emulator_manager_dialog.dart';
import 'ui/dialogs/error_dialog.dart';
import 'ui/dialogs/game_dialog.dart';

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

  Future<void> _launch(Game game) async {
    final result = await widget.model.launchGame(game);
    if (!result.isSuccess && mounted) {
      await showLaunchErrorDialog(context, result);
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
            tooltip: 'エミュレータ管理',
            icon: const Icon(Icons.settings_applications),
            onPressed: () =>
                showEmulatorManagerDialog(context: context, model: model),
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
            final games = model.games;
            if (games.isEmpty) {
              return const Center(child: Text('ROM ファイルをドラッグ&ドロップして登録してください'));
            }
            return ListView.builder(
              itemCount: games.length,
              itemBuilder: (context, index) {
                final game = games[index];
                final isSelected = model.selectedGameId == game.id;
                return GestureDetector(
                  onDoubleTap: () => _launch(game),
                  child: ListTile(
                    selected: isSelected,
                    leading: _CoverThumbnail(model: model, game: game),
                    title: Text(game.title),
                    subtitle: Text(game.romPath),
                    onTap: () => model.setSelectedGameId(game.id),
                    onLongPress: () => showGameDialog(
                      context: context,
                      model: model,
                      existingGame: game,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CoverThumbnail extends StatelessWidget {
  const _CoverThumbnail({required this.model, required this.game});

  final LibraryModel model;
  final Game game;

  @override
  Widget build(BuildContext context) {
    final coverImage = game.coverImage;
    if (coverImage == null) {
      return const SizedBox(
        width: 40,
        height: 40,
        child: ColoredBox(color: Colors.black12),
      );
    }
    return SizedBox(
      width: 40,
      height: 40,
      child: Image.file(
        File('${model.paths.coversDir.path}/$coverImage'),
        fit: BoxFit.cover,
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
