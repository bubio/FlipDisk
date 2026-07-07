import 'dart:io';

const _targetExtensions = {'d88', 'm3u'};

/// フォルダ一括取込で検出した ROM 候補（仕様書 §4.1.2）。
class BulkImportCandidate {
  const BulkImportCandidate({required this.romPath, required this.title});

  final String romPath;
  final String title;
}

/// [rootPath] 以下を再帰的に走査し、対象拡張子（`.d88` / `.m3u`、大文字小文字を
/// 区別しない）のファイルを列挙する。それ以外の拡張子は無視する。
Future<List<String>> findRomFiles(String rootPath) async {
  final dir = Directory(rootPath);
  if (!await dir.exists()) return [];
  final paths = <String>[];
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (_targetExtensions.contains(_extensionOf(entity.path))) {
      paths.add(entity.path);
    }
  }
  return paths;
}

/// [romPaths] からタイトル初期値を決定する純関数（仕様書 §4.1.2 の規則 3）。
/// 同一の親フォルダに ROM が 1 つだけなら親フォルダ名、複数あれば各ファイル名
/// （拡張子なし）をタイトルにする。結果はパスの辞書順で安定させる。
List<BulkImportCandidate> decideTitles(List<String> romPaths) {
  final sorted = [...romPaths]..sort();
  final countByParent = <String, int>{};
  for (final path in sorted) {
    final parent = _parentPathOf(path);
    countByParent[parent] = (countByParent[parent] ?? 0) + 1;
  }
  return [
    for (final path in sorted)
      BulkImportCandidate(
        romPath: path,
        title: countByParent[_parentPathOf(path)] == 1
            ? _parentFolderNameOf(path)
            : _basenameWithoutExtension(path),
      ),
  ];
}

/// [rootPath] を走査し、タイトル初期値を決定した候補一覧を返す。
Future<List<BulkImportCandidate>> scanFolderForImport(String rootPath) async {
  return decideTitles(await findRomFiles(rootPath));
}

String _extensionOf(String path) {
  final dotIndex = path.lastIndexOf('.');
  if (dotIndex == -1) return '';
  return path.substring(dotIndex + 1).toLowerCase();
}

String _basenameOf(String path) => path.replaceAll('\\', '/').split('/').last;

String _basenameWithoutExtension(String path) {
  final base = _basenameOf(path);
  final dotIndex = base.lastIndexOf('.');
  if (dotIndex <= 0) return base;
  return base.substring(0, dotIndex);
}

String _parentPathOf(String path) {
  final normalized = path.replaceAll('\\', '/');
  final lastSlash = normalized.lastIndexOf('/');
  return lastSlash == -1 ? '' : normalized.substring(0, lastSlash);
}

String _parentFolderNameOf(String path) => _basenameOf(_parentPathOf(path));
