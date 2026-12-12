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

/// URL を OS へ渡す処理。テストでは実アプリ（bubilator88 等）を起動しないよう
/// 差し替えるために注入できる。
typedef UrlOpener = Future<void> Function(String url);

/// 起動前チェック（executable / romPath の存在確認）を行い、問題なければ
/// プレースホルダー展開済みの引数でプロセスを起動する（仕様書 §4.5）。
/// 起動したプロセスの監視・制御はしない。
Future<LaunchResult> launchGame({
  required Game game,
  required Emulator emulator,
  required AppPaths paths,
  UrlOpener? openUrl,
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

  try {
    // URL 起動モード（カスタム URL スキーム対応）。`arguments` を URL テンプレート
    // として展開し、OS の URL ハンドラ経由で起動する。generic な arguments
    // テンプレート + 手エンコードだと日本語・スペース混じりのパス（PC-88 ゲームでは
    // 常態）が壊れるため、`buildLaunchUrl` が展開値のみ `%20` 準拠でエンコードする。
    // FlipDisk 本体は特定スキーム（bubilator88 等）を一切知らず、Emulator の
    // 登録（launchMode=url + テンプレート）だけで対応する（仕様書 §8.2）。
    if (emulator.launchMode == LaunchMode.url) {
      final url = await buildLaunchUrl(
        template: emulator.arguments,
        game: game,
        paths: paths,
        paramDefs: emulator.paramDefs,
      );
      await (openUrl ?? _openUrl)(url);
      return const LaunchResult.success();
    }

    final args = await expandArguments(
      arguments: emulator.arguments,
      game: game,
      paths: paths,
      paramDefs: emulator.paramDefs,
    );
    final workingDir = File(game.romPath).absolute.parent.path;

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

/// 展開済み [url] を OS の URL ハンドラで開く。macOS が第一ターゲット
/// （仕様書 §8）。Windows / Linux は各 OS の標準オープナへ委譲する。
Future<void> _openUrl(String url) async {
  if (Platform.isMacOS) {
    await Process.start('open', [url]);
  } else if (Platform.isWindows) {
    // cmd の start は第 1 引数をウィンドウタイトルと解釈するため空文字を置く。
    await Process.start('cmd', ['/c', 'start', '', url]);
  } else {
    await Process.start('xdg-open', [url]);
  }
}
