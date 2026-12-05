import 'package:material_ui/material_ui.dart';

import '../../library_model.dart';
import '../dialogs/emulator_manager_dialog.dart';

/// 設定ダイアログ（仕様書 §9: エミュレータ管理と効果音オン/オフのみ）。
Future<void> showSettingsDialog({
  required BuildContext context,
  required LibraryModel model,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _SettingsDialog(model: model),
  );
}

class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog({required this.model});

  final LibraryModel model;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('設定'),
      content: SizedBox(
        width: 360,
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: const Key('emulatorManagerEntry'),
                  leading: const Icon(Icons.settings_applications),
                  title: const Text('エミュレータ管理'),
                  onTap: () =>
                      showEmulatorManagerDialog(context: context, model: model),
                ),
                SwitchListTile(
                  key: const Key('soundEnabledSwitch'),
                  secondary: const Icon(Icons.volume_up),
                  title: const Text('効果音'),
                  value: model.soundEnabled,
                  onChanged: (value) => model.setSoundEnabled(value),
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
