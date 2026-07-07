import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../library_model.dart';
import '../../models/emulator.dart';

/// エミュレータの一覧・追加・編集・削除ダイアログ。
Future<void> showEmulatorManagerDialog({
  required BuildContext context,
  required LibraryModel model,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _EmulatorManagerDialog(model: model),
  );
}

class _EmulatorManagerDialog extends StatelessWidget {
  const _EmulatorManagerDialog({required this.model});

  final LibraryModel model;

  Future<void> _showForm(BuildContext context, {Emulator? existing}) {
    return showDialog<void>(
      context: context,
      builder: (context) =>
          _EmulatorFormDialog(model: model, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('エミュレータ管理'),
      content: SizedBox(
        width: 420,
        height: 320,
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) {
            final emulators = model.emulators;
            return Column(
              children: [
                Expanded(
                  child: emulators.isEmpty
                      ? const Center(child: Text('エミュレータ未登録'))
                      : ListView.builder(
                          itemCount: emulators.length,
                          itemBuilder: (context, index) {
                            final emulator = emulators[index];
                            return ListTile(
                              title: Text(emulator.name),
                              subtitle: Text(emulator.executable),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit),
                                    onPressed: () =>
                                        _showForm(context, existing: emulator),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete),
                                    onPressed: () =>
                                        model.deleteEmulator(emulator.id),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _showForm(context),
                    icon: const Icon(Icons.add),
                    label: const Text('追加'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('閉じる'),
        ),
      ],
    );
  }
}

class _EmulatorFormDialog extends StatefulWidget {
  const _EmulatorFormDialog({required this.model, this.existing});

  final LibraryModel model;
  final Emulator? existing;

  @override
  State<_EmulatorFormDialog> createState() => _EmulatorFormDialogState();
}

class _EmulatorFormDialogState extends State<_EmulatorFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _executableController;
  late final TextEditingController _argumentsController;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _executableController = TextEditingController(
      text: existing?.executable ?? '',
    );
    _argumentsController = TextEditingController(
      text: existing?.arguments ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _executableController.dispose();
    _argumentsController.dispose();
    super.dispose();
  }

  Future<void> _pickExecutable() async {
    final file = await openFile();
    if (file != null) {
      setState(() => _executableController.text = file.path);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final executable = _executableController.text.trim();
    final arguments = _argumentsController.text.trim();
    if (name.isEmpty || executable.isEmpty) return;

    final existing = widget.existing;
    if (existing == null) {
      await widget.model.addEmulator(
        name: name,
        executable: executable,
        arguments: arguments,
      );
    } else {
      existing.name = name;
      existing.executable = executable;
      existing.arguments = arguments;
      await widget.model.updateEmulator(existing);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'エミュレータを追加' : 'エミュレータを編集'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('emulatorNameField'),
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('emulatorExecutableField'),
                    controller: _executableController,
                    decoration: const InputDecoration(labelText: 'Executable'),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.folder_open),
                  onPressed: _pickExecutable,
                ),
              ],
            ),
            TextField(
              key: const Key('emulatorArgumentsField'),
              controller: _argumentsController,
              decoration: const InputDecoration(labelText: 'Arguments'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
