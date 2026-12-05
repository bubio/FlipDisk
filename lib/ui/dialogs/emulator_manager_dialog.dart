import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/param_def.dart';
import '../../services/placeholder.dart';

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

/// paramDefs 編集表の 1 行分。ParamDef と TextEditingController の橋渡し
/// （仕様書 §5.4）。
class _ParamDefRow {
  _ParamDefRow({ParamDef? def})
    : keyController = TextEditingController(text: def?.key ?? ''),
      labelController = TextEditingController(text: def?.label ?? ''),
      choicesController = TextEditingController(
        text: (def?.choices ?? const []).join('|'),
      ),
      defaultValueController = TextEditingController(
        text: def?.defaultValue ?? '',
      ),
      type = def?.type ?? ParamType.text;

  final TextEditingController keyController;
  final TextEditingController labelController;
  final TextEditingController choicesController;
  final TextEditingController defaultValueController;
  ParamType type;

  ParamDef toParamDef() {
    return ParamDef(
      key: keyController.text.trim(),
      label: labelController.text.trim(),
      type: type,
      choices: type == ParamType.choice
          ? choicesController.text
                .split('|')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
          : const [],
      defaultValue: defaultValueController.text.trim(),
    );
  }

  void dispose() {
    keyController.dispose();
    labelController.dispose();
    choicesController.dispose();
    defaultValueController.dispose();
  }
}

class _EmulatorFormDialogState extends State<_EmulatorFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _executableController;
  late final TextEditingController _argumentsController;
  late LaunchMode _launchMode;
  late final List<_ParamDefRow> _paramDefRows;
  String? _paramDefsError;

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
    _launchMode = existing?.launchMode ?? LaunchMode.commandLine;
    _paramDefRows = [
      for (final def in existing?.paramDefs ?? const []) _ParamDefRow(def: def),
    ];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _executableController.dispose();
    _argumentsController.dispose();
    for (final row in _paramDefRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _pickExecutable() async {
    final file = await openFile();
    if (file != null) {
      setState(() => _executableController.text = file.path);
    }
  }

  void _addParamDefRow() {
    setState(() => _paramDefRows.add(_ParamDefRow()));
  }

  void _removeParamDefRow(int index) {
    setState(() {
      _paramDefRows.removeAt(index).dispose();
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final executable = _executableController.text.trim();
    final arguments = _argumentsController.text.trim();
    if (name.isEmpty || executable.isEmpty) return;

    final paramDefs = _paramDefRows.map((row) => row.toParamDef()).toList();
    final errors = validateParamDefs(paramDefs);
    if (errors.isNotEmpty) {
      setState(() => _paramDefsError = errors.join('\n'));
      return;
    }

    final existing = widget.existing;
    if (existing == null) {
      await widget.model.addEmulator(
        name: name,
        executable: executable,
        arguments: arguments,
        launchMode: _launchMode,
        paramDefs: paramDefs,
      );
    } else {
      existing.name = name;
      existing.executable = executable;
      existing.arguments = arguments;
      existing.launchMode = _launchMode;
      existing.paramDefs = paramDefs;
      await widget.model.updateEmulator(existing);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'エミュレータを追加' : 'エミュレータを編集'),
      content: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                        decoration: const InputDecoration(
                          labelText: 'Executable',
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.folder_open),
                      onPressed: _pickExecutable,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<LaunchMode>(
                  key: const Key('emulatorLaunchModeDropdown'),
                  initialValue: _launchMode,
                  decoration: const InputDecoration(labelText: '起動方式'),
                  items: const [
                    DropdownMenuItem(
                      value: LaunchMode.commandLine,
                      child: Text('コマンドライン'),
                    ),
                    DropdownMenuItem(
                      value: LaunchMode.url,
                      child: Text('URL スキーム'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _launchMode = value);
                  },
                ),
                TextField(
                  key: const Key('emulatorArgumentsField'),
                  controller: _argumentsController,
                  decoration: InputDecoration(
                    labelText: _launchMode == LaunchMode.url
                        ? 'URL テンプレート'
                        : 'Arguments',
                    helperText: _launchMode == LaunchMode.url
                        ? '例: bubilator88://boot?arg=-{system}&arg={rom}'
                        : null,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '起動パラメータ定義',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                for (var i = 0; i < _paramDefRows.length; i++)
                  _ParamDefRowEditor(
                    row: _paramDefRows[i],
                    onTypeChanged: (type) =>
                        setState(() => _paramDefRows[i].type = type),
                    onDelete: () => _removeParamDefRow(i),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addParamDefRow,
                    icon: const Icon(Icons.add),
                    label: const Text('パラメータを追加'),
                  ),
                ),
                if (_paramDefsError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _paramDefsError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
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

class _ParamDefRowEditor extends StatelessWidget {
  const _ParamDefRowEditor({
    required this.row,
    required this.onTypeChanged,
    required this.onDelete,
  });

  final _ParamDefRow row;
  final ValueChanged<ParamType> onTypeChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: row.keyController,
                  decoration: const InputDecoration(labelText: 'キー'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: row.labelController,
                  decoration: const InputDecoration(labelText: '表示名'),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 130,
                child: DropdownButtonFormField<ParamType>(
                  initialValue: row.type,
                  decoration: const InputDecoration(labelText: '種別'),
                  items: const [
                    DropdownMenuItem(
                      value: ParamType.choice,
                      child: Text('choice'),
                    ),
                    DropdownMenuItem(
                      value: ParamType.text,
                      child: Text('text'),
                    ),
                    DropdownMenuItem(
                      value: ParamType.bank,
                      child: Text('bank'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) onTypeChanged(value);
                  },
                ),
              ),
              IconButton(icon: const Icon(Icons.delete), onPressed: onDelete),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: row.choicesController,
                  enabled: row.type == ParamType.choice,
                  decoration: const InputDecoration(labelText: '選択肢(|区切り)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: row.defaultValueController,
                  decoration: const InputDecoration(labelText: '既定値'),
                ),
              ),
            ],
          ),
          const Divider(),
        ],
      ),
    );
  }
}
