import 'package:cupertino_ui/cupertino_ui.dart';

import '../../services/launcher.dart';

/// 起動失敗時に「何が・どのパスで」失敗したかを表示するダイアログ（仕様書 §4.6）。
Future<void> showLaunchErrorDialog(BuildContext context, LaunchResult result) {
  final message = switch (result.reason) {
    LaunchFailureReason.executableNotFound => '実行ファイルが見つかりません:\n${result.path}',
    LaunchFailureReason.romNotFound => 'ROM ファイルが見つかりません:\n${result.path}',
    LaunchFailureReason.processStartFailed => 'プロセスの起動に失敗しました:\n${result.path}',
    null => '不明なエラーが発生しました。',
  };
  return showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: const Text('起動に失敗しました'),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// 「Finder で開く」のファイルマネージャ起動失敗を表示する。
Future<void> showRevealErrorDialog(BuildContext context, String path) {
  return showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: const Text('ファイルマネージャを開けませんでした'),
      content: Text(path),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
