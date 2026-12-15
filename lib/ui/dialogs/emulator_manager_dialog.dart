import 'package:file_selector/file_selector.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/param_def.dart';
import '../../services/placeholder.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

/// エミュレータの一覧・追加・編集・削除ダイアログ。
Future<void> showEmulatorManagerDialog({
  required BuildContext context,
  required LibraryModel model,
}) {
  return showMacDialog<void>(
    context: context,
    builder: (context) => _EmulatorManagerDialog(model: model),
  );
}

class _EmulatorManagerDialog extends StatelessWidget {
  const _EmulatorManagerDialog({required this.model});

  final LibraryModel model;

  Future<void> _showForm(BuildContext context, {Emulator? existing}) {
    return showMacDialog<void>(
      context: context,
      builder: (context) =>
          _EmulatorFormDialog(model: model, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final content = SizedBox(
      height: 300,
      child: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final emulators = model.emulators;
          return Column(
            children: [
              Expanded(
                child: emulators.isEmpty
                    ? Center(
                        child: Text(
                          strings.noEmulators,
                          style: TextStyle(
                            fontSize: 13,
                            color: CupertinoDynamicColor.resolve(
                              CupertinoColors.secondaryLabel,
                              context,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: emulators.length,
                        itemBuilder: (context, index) {
                          final emulator = emulators[index];
                          return MacListRow(
                            icon: CupertinoIcons.square_grid_2x2,
                            title: emulator.name,
                            subtitle: emulator.executable,
                            trailing: [
                              MacIconButton(
                                icon: CupertinoIcons.pencil,
                                semanticLabel: strings.edit,
                                onPressed: () =>
                                    _showForm(context, existing: emulator),
                              ),
                              MacIconButton(
                                icon: CupertinoIcons.delete,
                                semanticLabel: strings.delete,
                                color: CupertinoColors.systemRed,
                                onPressed: () =>
                                    model.deleteEmulator(emulator.id),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: MacButton(
                  label: strings.add,
                  icon: CupertinoIcons.add,
                  onPressed: () => _showForm(context),
                ),
              ),
            ],
          );
        },
      ),
    );
    return MacDialog(
      title: strings.emulatorManager,
      width: 480,
      actions: [
        const Spacer(),
        MacButton(
          label: strings.close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: content,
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
    final errors = validateParamDefs(
      paramDefs,
      strings: AppStrings.of(context),
    );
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
    final strings = AppStrings.of(context);
    final content = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MacTextField(
            key: const Key('emulatorNameField'),
            label: strings.nameField,
            controller: _nameController,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MacTextField(
                  key: const Key('emulatorExecutableField'),
                  label: strings.executableField,
                  controller: _executableController,
                ),
              ),
              const SizedBox(width: 6),
              MacIconButton(
                icon: CupertinoIcons.folder,
                semanticLabel: strings.chooseExecutable,
                onPressed: _pickExecutable,
              ),
            ],
          ),
          const SizedBox(height: 10),
          MacPopupButton<LaunchMode>(
            key: const Key('emulatorLaunchModeDropdown'),
            label: strings.launchModeField,
            value: _launchMode,
            items: [
              MacPopupOption(
                LaunchMode.commandLine,
                strings.launchModeCommandLine,
              ),
              MacPopupOption(LaunchMode.url, strings.launchModeUrl),
            ],
            onChanged: (value) => setState(() => _launchMode = value),
          ),
          const SizedBox(height: 10),
          MacTextField(
            key: const Key('emulatorArgumentsField'),
            label: _launchMode == LaunchMode.url
                ? strings.urlTemplateField
                : strings.argumentsField,
            controller: _argumentsController,
            placeholder: _launchMode == LaunchMode.url
                ? strings.urlTemplateHint
                : null,
          ),
          const SizedBox(height: 14),
          MacSectionLabel(strings.paramDefsSection),
          for (var i = 0; i < _paramDefRows.length; i++)
            _ParamDefRowEditor(
              row: _paramDefRows[i],
              onTypeChanged: (type) =>
                  setState(() => _paramDefRows[i].type = type),
              onDelete: () => _removeParamDefRow(i),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: MacButton(
              label: strings.addParameter,
              icon: CupertinoIcons.add,
              onPressed: _addParamDefRow,
            ),
          ),
          if (_paramDefsError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _paramDefsError!,
                style: TextStyle(
                  fontSize: 11,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.systemRed,
                    context,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return MacDialog(
      title: widget.existing == null
          ? strings.addEmulatorTitle
          : strings.editEmulatorTitle,
      width: 620,
      actions: [
        const Spacer(),
        MacButton(
          label: strings.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 4),
        MacButton(
          label: strings.save,
          style: MacButtonStyle.primary,
          onPressed: _save,
        ),
      ],
      child: content,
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
    final strings = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MacTextField(
                  controller: row.keyController,
                  label: strings.paramKey,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MacTextField(
                  controller: row.labelController,
                  label: strings.paramLabel,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 130,
                child: MacPopupButton<ParamType>(
                  label: strings.paramType,
                  value: row.type,
                  items: const [
                    MacPopupOption(ParamType.choice, 'choice'),
                    MacPopupOption(ParamType.text, 'text'),
                    MacPopupOption(ParamType.bank, 'bank'),
                  ],
                  onChanged: onTypeChanged,
                ),
              ),
              MacIconButton(
                icon: CupertinoIcons.delete,
                semanticLabel: strings.removeParameter,
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MacTextField(
                  controller: row.choicesController,
                  label: strings.paramChoices,
                  enabled: row.type == ParamType.choice,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MacTextField(
                  controller: row.defaultValueController,
                  label: strings.paramDefault,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const MacDivider(),
        ],
      ),
    );
  }
}
