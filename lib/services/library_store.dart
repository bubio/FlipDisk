import 'dart:convert';
import 'dart:io';

import '../models/library_data.dart';
import 'app_paths.dart';

/// `LibraryStore.load` の結果。破損データを `.bak` へ退避したかどうかを
/// 呼び出し元（UI 側の通知）へ伝える（仕様書 §4.6）。
class LibraryLoadResult {
  LibraryLoadResult({required this.data, required this.wasCorrupted});

  final LibraryData data;
  final bool wasCorrupted;
}

/// `library.json` の読込・原子的書込を担うストア（仕様書 §6.3）。
class LibraryStore {
  LibraryStore(this.paths);

  final AppPaths paths;

  Future<LibraryLoadResult> load() async {
    final file = paths.libraryFile;
    if (!await file.exists()) {
      return LibraryLoadResult(data: LibraryData(), wasCorrupted: false);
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

  Future<void> save(LibraryData data) async {
    final file = paths.libraryFile;
    final tmpFile = File('${file.path}.tmp');
    await tmpFile.writeAsString(jsonEncode(data.toJson()));
    await tmpFile.rename(file.path);
  }
}
