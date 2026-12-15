import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/app_theme.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';
import '../dialogs/emulator_manager_dialog.dart';

/// 設定ダイアログ（仕様書 §9: エミュレータ管理と効果音オン/オフ、表示言語、外観）。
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
    final strings = AppStrings.of(context);
    final content = ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: MacPopupButton<AppLanguage>(
                key: const Key('languageDropdown'),
                label: strings.languageLabel,
                value: model.language,
                items: [
                  MacPopupOption(AppLanguage.ja, strings.japanese),
                  MacPopupOption(AppLanguage.en, strings.english),
                ],
                onChanged: (value) => model.setLanguage(value),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: MacPopupButton<AppThemeMode>(
                key: const Key('themeDropdown'),
                label: strings.themeLabel,
                value: model.themeMode,
                items: [
                  MacPopupOption(AppThemeMode.light, strings.themeLight),
                  MacPopupOption(AppThemeMode.dark, strings.themeDark),
                  MacPopupOption(AppThemeMode.system, strings.themeSystem),
                ],
                onChanged: (value) => model.setThemeMode(value),
              ),
            ),
            const SizedBox(height: 10),
            const MacDivider(),
            const SizedBox(height: 4),
            MacListRow(
              key: const Key('emulatorManagerEntry'),
              icon: CupertinoIcons.settings,
              title: strings.emulatorManager,
              onTap: () =>
                  showEmulatorManagerDialog(context: context, model: model),
            ),
            const SizedBox(height: 8),
            const MacDivider(),
            const SizedBox(height: 4),
            MacSwitchRow(
              key: const Key('soundEnabledSwitch'),
              icon: CupertinoIcons.volume_up,
              label: strings.soundEffects,
              value: model.soundEnabled,
              onChanged: (value) => model.setSoundEnabled(value),
            ),
          ],
        );
      },
    );
    return MacDialog(
      title: strings.settings,
      width: 380,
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
