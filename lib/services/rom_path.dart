import 'dart:io';

/// ROM Path の重複判定に使う正規化キー。同じファイルを指す表記揺れ
/// （前後空白・`.` / `..`・相対パス）を同じキーに揃える。
///
/// シンボリックリンクは解決しない（登録ダイアログでは存在しないパスも
/// 入力できるため）。Windows はファイルシステムが大文字小文字を区別しないので
/// 小文字に揃える。
String romPathIdentity(String romPath) {
  final trimmed = romPath.trim();
  if (trimmed.isEmpty) return '';
  var normalized = File(trimmed).absolute.uri.normalizePath().toFilePath();
  if (Platform.isWindows) {
    normalized = normalized.toLowerCase();
  }
  return normalized;
}
