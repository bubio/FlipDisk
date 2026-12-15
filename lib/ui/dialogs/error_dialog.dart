import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../services/launcher.dart';

/// 起動失敗時に「何が・どのパスで」失敗したかを表示するダイアログ（仕様書 §4.6）。
Future<void> showLaunchErrorDialog(BuildContext context, LaunchResult result) {
  final strings = AppStrings.of(context);
  final message = switch (result.reason) {
    LaunchFailureReason.executableNotFound => strings.executableNotFound(
      result.path ?? '',
    ),
    LaunchFailureReason.romNotFound => strings.romNotFound(result.path ?? ''),
    LaunchFailureReason.processStartFailed => strings.processStartFailed(
      result.path ?? '',
    ),
    null => strings.unknownError,
  };
  return showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text(strings.launchFailedTitle),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.ok),
        ),
      ],
    ),
  );
}

/// 「Finder で開く」のファイルマネージャ起動失敗を表示する。
Future<void> showRevealErrorDialog(BuildContext context, String path) {
  final strings = AppStrings.of(context);
  return showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text(strings.fileManagerFailedTitle),
      content: Text(path),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.ok),
        ),
      ],
    ),
  );
}
