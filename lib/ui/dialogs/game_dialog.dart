import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../library_model.dart';
import '../../models/game.dart';

/// ゲームの登録・編集ダイアログ（仕様書 §6.2）。
/// [existingGame] を渡すと編集モードになる。[initialRomPath] / [initialTitle] は
/// D&D 登録時の初期値として使う。
Future<void> showGameDialog({
  required BuildContext context,
  required LibraryModel model,
  Game? existingGame,
  String? initialRomPath,
  String? initialTitle,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _GameDialog(
      model: model,
      existingGame: existingGame,
      initialRomPath: initialRomPath,
      initialTitle: initialTitle,
    ),
  );
}

/// 確認ダイアログを表示したうえで [game] を削除する。棚 UI の右クリック
/// メニューと編集ダイアログの「削除」ボタンの両方から使う。
Future<bool> confirmAndDeleteGame(
  BuildContext context,
  LibraryModel model,
  Game game,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('ゲームを削除'),
      content: Text('「${game.title}」を削除しますか？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('削除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await model.deleteGame(game.id);
    return true;
  }
  return false;
}

class _GameDialog extends StatefulWidget {
  const _GameDialog({
    required this.model,
    this.existingGame,
    this.initialRomPath,
    this.initialTitle,
  });

  final LibraryModel model;
  final Game? existingGame;
  final String? initialRomPath;
  final String? initialTitle;

  @override
  State<_GameDialog> createState() => _GameDialogState();
}

class _GameDialogState extends State<_GameDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _romPathController;
  String? _emulatorId;
  String? _pendingCoverPath;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingGame;
    _titleController = TextEditingController(
      text: existing?.title ?? widget.initialTitle ?? '',
    );
    _romPathController = TextEditingController(
      text: existing?.romPath ?? widget.initialRomPath ?? '',
    );

    final emulators = widget.model.emulators;
    final existingEmulatorId = existing?.emulatorId;
    final hasExistingEmulator =
        existingEmulatorId != null &&
        emulators.any((e) => e.id == existingEmulatorId);
    _emulatorId = hasExistingEmulator
        ? existingEmulatorId
        : (emulators.isNotEmpty ? emulators.first.id : null);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _romPathController.dispose();
    super.dispose();
  }

  Future<void> _pickRomPath() async {
    final file = await openFile();
    if (file != null) {
      setState(() => _romPathController.text = file.path);
    }
  }

  Future<void> _pickCoverImage() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '画像', extensions: ['png', 'jpg', 'jpeg', 'webp']),
      ],
    );
    if (file != null) {
      setState(() => _pendingCoverPath = file.path);
    }
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final romPath = _romPathController.text.trim();
    final emulatorId = _emulatorId;
    if (title.isEmpty || romPath.isEmpty || emulatorId == null) {
      return;
    }

    final existing = widget.existingGame;
    Game game;
    if (existing == null) {
      game = await widget.model.addGame(
        title: title,
        romPath: romPath,
        emulatorId: emulatorId,
      );
    } else {
      existing.title = title;
      existing.romPath = romPath;
      existing.emulatorId = emulatorId;
      await widget.model.updateGame(existing);
      game = existing;
    }

    final pendingCover = _pendingCoverPath;
    if (pendingCover != null) {
      await widget.model.setCoverImage(game.id, pendingCover);
    }

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existingGame;
    if (existing == null) return;
    final deleted = await confirmAndDeleteGame(context, widget.model, existing);
    if (deleted && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final emulators = widget.model.emulators;
    final existingCover = widget.existingGame?.coverImage;
    return AlertDialog(
      title: Text(widget.existingGame == null ? 'ゲームを追加' : 'ゲームを編集'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('gameTitleField'),
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('gameRomPathField'),
                    controller: _romPathController,
                    decoration: const InputDecoration(labelText: 'ROM Path'),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.folder_open),
                  onPressed: _pickRomPath,
                ),
              ],
            ),
            DropdownButtonFormField<String>(
              key: const Key('gameEmulatorDropdown'),
              initialValue: _emulatorId,
              decoration: const InputDecoration(labelText: 'Emulator'),
              items: [
                for (final emulator in emulators)
                  DropdownMenuItem(
                    value: emulator.id,
                    child: Text(emulator.name),
                  ),
              ],
              onChanged: (value) => setState(() => _emulatorId = value),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (_pendingCoverPath != null)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Image.file(
                      File(_pendingCoverPath!),
                      fit: BoxFit.cover,
                    ),
                  )
                else if (existingCover != null)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Image.file(
                      File(
                        '${widget.model.paths.coversDir.path}/$existingCover',
                      ),
                      fit: BoxFit.cover,
                    ),
                  ),
                TextButton(
                  onPressed: _pickCoverImage,
                  child: const Text('カバー画像を選択'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (widget.existingGame != null)
          TextButton(onPressed: _delete, child: const Text('削除')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
