import 'package:cupertino_ui/cupertino_ui.dart';

import '../../library_model.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';
import '../dialogs/emulator_manager_dialog.dart';

/// 設定ダイアログ（仕様書 §9: エミュレータ管理と効果音オン/オフのみ）。
Future<void> showSettingsDialog({
  required BuildContext context,
  required LibraryModel model,
}) {
  return showMacDialog<void>(
    context: context,
    builder: (context) => _SettingsDialog(model: model),
  );
}

class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog({required this.model});

  final LibraryModel model;

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MacListRow(
              key: const Key('emulatorManagerEntry'),
              icon: CupertinoIcons.settings,
              title: 'エミュレータ管理',
              onTap: () =>
                  showEmulatorManagerDialog(context: context, model: model),
            ),
            const SizedBox(height: 8),
            const MacDivider(),
            const SizedBox(height: 4),
            MacSwitchRow(
              key: const Key('soundEnabledSwitch'),
              icon: CupertinoIcons.volume_up,
              label: '効果音',
              value: model.soundEnabled,
              onChanged: (value) => model.setSoundEnabled(value),
            ),
          ],
        );
      },
    );
    return MacDialog(
      title: '設定',
      width: 380,
      actions: [
        const Spacer(),
        MacButton(label: '閉じる', onPressed: () => Navigator.of(context).pop()),
      ],
      child: content,
    );
  }
}
