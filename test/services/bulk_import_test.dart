import 'dart:io';

import 'package:flipdisk/services/bulk_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_bulk_import_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('decideTitles（純関数）', () {
    test('1 フォルダに ROM が 1 つだけなら親フォルダ名をタイトルにする', () {
      final candidates = decideTitles(['/lib/アークス２/アークス２.d88']);
      expect(candidates, hasLength(1));
      expect(candidates.single.title, 'アークス２');
      expect(candidates.single.romPath, '/lib/アークス２/アークス２.d88');
    });

    test('1 フォルダに ROM が複数あれば各ファイル名（拡張子なし）をタイトルにする', () {
      final candidates = decideTitles(['/lib/あ/ゲームB.d88', '/lib/あ/ゲームA.d88']);
      expect(candidates.map((c) => c.title).toList(), ['ゲームA', 'ゲームB']);
    });

    test('結果はパスの辞書順で安定する', () {
      final candidates = decideTitles([
        '/lib/あ/z.d88',
        '/lib/あ/a.d88',
        '/lib/あ/m.d88',
      ]);
      expect(candidates.map((c) => c.romPath).toList(), [
        '/lib/あ/a.d88',
        '/lib/あ/m.d88',
        '/lib/あ/z.d88',
      ]);
    });

    test('フォルダが異なれば ROM 数は独立してカウントする（片方は単独、片方は複数）', () {
      final candidates = decideTitles([
        '/lib/あ/Ys.d88',
        '/lib/い/ゲームA.d88',
        '/lib/い/ゲームB.d88',
      ]);
      final byPath = {for (final c in candidates) c.romPath: c.title};
      expect(byPath['/lib/あ/Ys.d88'], 'あ');
      expect(byPath['/lib/い/ゲームA.d88'], 'ゲームA');
      expect(byPath['/lib/い/ゲームB.d88'], 'ゲームB');
    });
  });

  group('findRomFiles（実 I/O）', () {
    test('対象拡張子（.d88 / .m3u）のみ列挙し、それ以外は無視する', () async {
      await File('${tempDir.path}/game.d88').writeAsString('x');
      await File('${tempDir.path}/game.m3u').writeAsString('x');
      await File('${tempDir.path}/readme.txt').writeAsString('x');
      await File('${tempDir.path}/game.zip').writeAsString('x');

      final found = await findRomFiles(tempDir.path);

      expect(found, hasLength(2));
      expect(found.any((p) => p.endsWith('game.d88')), isTrue);
      expect(found.any((p) => p.endsWith('game.m3u')), isTrue);
    });

    test('拡張子は大文字小文字を区別しない（.D88 も検出する）', () async {
      await File('${tempDir.path}/game.D88').writeAsString('x');

      final found = await findRomFiles(tempDir.path);

      expect(found, hasLength(1));
      expect(found.single, endsWith('game.D88'));
    });

    test('サブフォルダを再帰的に走査する', () async {
      final subDir = Directory('${tempDir.path}/あ/アークス２');
      await subDir.create(recursive: true);
      await File('${subDir.path}/アークス２.d88').writeAsString('x');
      await File('${tempDir.path}/直下.d88').writeAsString('x');

      final found = await findRomFiles(tempDir.path);

      expect(found, hasLength(2));
    });
  });

  test('scanFolderForImport: 実フォルダ構成を走査してタイトル規則を適用する', () async {
    final single = Directory('${tempDir.path}/アークス２');
    await single.create(recursive: true);
    await File('${single.path}/ｱｰｸｽ２.d88').writeAsString('x');

    final multi = Directory('${tempDir.path}/あ');
    await multi.create(recursive: true);
    await File('${multi.path}/ゲームA.d88').writeAsString('x');
    await File('${multi.path}/ゲームB.d88').writeAsString('x');

    final candidates = await scanFolderForImport(tempDir.path);

    final byPath = {for (final c in candidates) c.romPath: c.title};
    expect(byPath['${single.path}/ｱｰｸｽ２.d88'], 'アークス２');
    expect(byPath['${multi.path}/ゲームA.d88'], 'ゲームA');
    expect(byPath['${multi.path}/ゲームB.d88'], 'ゲームB');
  });
}
