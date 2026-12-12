import 'dart:io';

/// プロセス起動。テストでは実プロセスを起動しないよう差し替えるために注入できる。
typedef ProcessStarter = Future<void> Function(
  String executable,
  List<String> arguments,
);

/// 「ファイルマネージャで表示」の実行コマンド。
class RevealCommand {
  const RevealCommand(this.executable, this.arguments);

  final String executable;
  final List<String> arguments;
}

/// メニュー項目の表示名（OS ごとのファイルマネージャ名）。
String get revealMenuLabel {
  if (Platform.isMacOS) return 'Finderで開く';
  if (Platform.isWindows) return 'エクスプローラーで開く';
  return 'ファイルマネージャで開く';
}

/// [path] をファイルマネージャで表示するコマンドを組み立てる。
///
/// - macOS: Finder でそのファイルを選択状態にして開く（`open -R`）
/// - Windows: エクスプローラで選択状態にして開く（`explorer /select,`）
/// - Linux: 「このファイルを選択状態で開く」統一手段が無いため親ディレクトリを開く
///
/// 全 OS 分をテストできるよう、OS 判定は引数で受け取る。
RevealCommand buildRevealCommand(
  String path, {
  required bool isMacOS,
  required bool isWindows,
}) {
  final absolute = File(path).absolute.path;
  if (isMacOS) return RevealCommand('open', ['-R', absolute]);
  if (isWindows) return RevealCommand('explorer', ['/select,$absolute']);
  return RevealCommand('xdg-open', [File(absolute).parent.path]);
}

/// [path] を OS のファイルマネージャで表示する。起動に失敗したら false を返す。
Future<bool> revealInFileManager(String path, {ProcessStarter? start}) async {
  final command = buildRevealCommand(
    path,
    isMacOS: Platform.isMacOS,
    isWindows: Platform.isWindows,
  );
  try {
    await (start ?? Process.start)(command.executable, command.arguments);
    return true;
  } on ProcessException {
    return false;
  }
}
