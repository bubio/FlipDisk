import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// アプリデータの保存先（`library.json` / `covers/` / `saves/`）を解決する
/// （仕様書 §6.3）。
class AppPaths {
  AppPaths(this.root);

  final Directory root;

  /// `path_provider` の標準アプリデータディレクトリを基点に解決し、
  /// 初回起動時に必要なディレクトリを作成する。
  static Future<AppPaths> resolve() async {
    final supportDir = await getApplicationSupportDirectory();
    final paths = AppPaths(supportDir);
    await paths.ensureDirectoriesExist();
    return paths;
  }

  Future<void> ensureDirectoriesExist() async {
    await root.create(recursive: true);
    await coversDir.create(recursive: true);
    await savesDir.create(recursive: true);
  }

  File get libraryFile => File('${root.path}/library.json');
  Directory get coversDir => Directory('${root.path}/covers');
  Directory get savesDir => Directory('${root.path}/saves');
}
