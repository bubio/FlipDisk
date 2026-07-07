import 'dart:io';

import '../models/emulator.dart';
import '../models/game.dart';
import 'app_paths.dart';
import 'placeholder.dart';

/// 起動失敗の原因（仕様書 §4.6: 何が・どのパスで失敗したかを表示するため）。
enum LaunchFailureReason { executableNotFound, romNotFound, processStartFailed }

/// `launchGame` の結果。失敗時は原因とそのパスを保持する。
class LaunchResult {
  const LaunchResult.success() : reason = null, path = null;

  const LaunchResult.failure(this.reason, this.path);

  final LaunchFailureReason? reason;
  final String? path;

  bool get isSuccess => reason == null;
}

/// 起動前チェック（executable / romPath の存在確認）を行い、問題なければ
/// プレースホルダー展開済みの引数でプロセスを起動する（仕様書 §4.5）。
/// 起動したプロセスの監視・制御はしない。
Future<LaunchResult> launchGame({
  required Game game,
  required Emulator emulator,
  required AppPaths paths,
}) async {
  final executablePath = emulator.executable;
  final executableExists =
      await File(executablePath).exists() ||
      await Directory(executablePath).exists();
  if (!executableExists) {
    return LaunchResult.failure(
      LaunchFailureReason.executableNotFound,
      executablePath,
    );
  }

  if (!await File(game.romPath).exists()) {
    return LaunchResult.failure(LaunchFailureReason.romNotFound, game.romPath);
  }

  final args = await expandArguments(
    arguments: emulator.arguments,
    game: game,
    paths: paths,
    paramDefs: emulator.paramDefs,
  );
  final workingDir = File(game.romPath).absolute.parent.path;

  try {
    if (Platform.isMacOS && executablePath.endsWith('.app')) {
      await Process.start('open', ['-a', executablePath, '--args', ...args]);
    } else {
      await Process.start(
        executablePath,
        args,
        mode: ProcessStartMode.detached,
        workingDirectory: workingDir,
      );
    }
    return const LaunchResult.success();
  } on ProcessException {
    return LaunchResult.failure(
      LaunchFailureReason.processStartFailed,
      executablePath,
    );
  }
}
