import 'dart:convert';
import 'dart:io';

import '../models/library_data.dart';
import 'app_paths.dart';

/// `LibraryStore.load` の結果。破損データを `.bak` へ退避したかどうかを
/// 呼び出し元（UI 側の通知）へ伝える（仕様書 §4.6）。
class LibraryLoadResult {
  LibraryLoadResult({
    required this.data,
    required this.wasCorrupted,
    this.isFirstRun = false,
  });

  final LibraryData data;
  final bool wasCorrupted;

  /// `library.json` が存在せず、初期データで始まったかどうか。
  final bool isFirstRun;
}

/// `library.json` の読込・原子的書込を担うストア（仕様書 §6.3）。
class LibraryStore {
  LibraryStore(this.paths);

  final AppPaths paths;

  /// 保存を直列化するためのチェーン。同じ `.tmp` ファイルを使うため、
  /// 保存同士が重なると先に終わった方が tmp をリネームで消し、
  /// 後から来た方が PathNotFoundException になる。
  Future<void> _saveChain = Future.value();

  Future<LibraryLoadResult> load() async {
    final file = paths.libraryFile;
    if (!await file.exists()) {
      return LibraryLoadResult(
        data: LibraryData(),
        wasCorrupted: false,
        isFirstRun: true,
      );
    }

    try {
      final raw = await file.readAsString();
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return LibraryLoadResult(
        data: LibraryData.fromJson(json),
        wasCorrupted: false,
      );
    } catch (_) {
      final backupFile = File('${file.path}.bak');
      if (await backupFile.exists()) {
        await backupFile.delete();
      }
      await file.rename(backupFile.path);
      return LibraryLoadResult(data: LibraryData(), wasCorrupted: true);
    }
  }

  Future<void> save(LibraryData data) {
    final run = _saveChain.then((_) => _saveNow(data));
    // 失敗してもチェーン自体は止めない。
    _saveChain = run.catchError((_) {});
    return run;
  }

  Future<void> _saveNow(LibraryData data) async {
    final file = paths.libraryFile;
    final tmpFile = File('${file.path}.tmp');
    await tmpFile.writeAsString(jsonEncode(data.toJson()));
    await tmpFile.rename(file.path);
  }
}
