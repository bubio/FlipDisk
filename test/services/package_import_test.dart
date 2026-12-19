import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/package_export.dart';
import 'package:flipdisk/services/package_import.dart';
import 'package:flipdisk/services/zip_writer.dart';
import 'package:flutter_test/flutter_test.dart';

const _headerSize = 0x2B0;

Uint8List _buildBankHeader(List<int> nameBytes) {
  final header = Uint8List(_headerSize);
  for (var i = 0; i < nameBytes.length && i < 17; i++) {
    header[i] = nameBytes[i];
  }
  ByteData.sublistView(header).setUint32(0x1C, _headerSize, Endian.little);
  return header;
}

Uint8List _concatBanks(List<Uint8List> banks) {
  final total = banks.fold<int>(0, (sum, b) => sum + b.length);
  final result = Uint8List(total);
  var offset = 0;
  for (final b in banks) {
    result.setRange(offset, offset + b.length, b);
    offset += b.length;
  }
  return result;
}

Uint8List _metaZip(
  String metaToml, {
  Map<String, Uint8List> extraEntries = const {},
}) {
  return buildZip([
    ZipEntryData(
      name: 'meta.toml',
      bytes: Uint8List.fromList(utf8.encode(metaToml)),
    ),
    for (final entry in extraEntries.entries)
      ZipEntryData(name: entry.key, bytes: entry.value),
  ]);
}

const _validMeta = 'schemaVersion = 1\ntitle = "Test"\n';

Future<PackageImportException> _expectImportFailure(
  Future<GamePackage> Function() action,
  PackageImportFailureReason reason,
) async {
  try {
    await action();
  } on PackageImportException catch (error) {
    expect(error.reason, reason);
    return error;
  }
  fail('PackageImportException($reason) was not thrown');
}

void main() {
  late Directory tempDir;
  late Directory coversDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_import_test_');
    coversDir = Directory('${tempDir.path}/covers');
    await coversDir.create();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Emulator xm8Emulator() => Emulator(
    id: 'xm8',
    name: 'XM8',
    executable: '/bin/echo',
    arguments: '{rom}',
    paramDefs: [
      ParamDef(
        key: 'system',
        label: 'BASIC',
        type: ParamType.choice,
        choices: const ['V1S', 'V1H', 'V2', 'N'],
        defaultValue: 'V2',
      ),
      ParamDef(
        key: 'clock',
        label: 'Clock',
        type: ParamType.choice,
        choices: const ['4', '8'],
        defaultValue: '4',
      ),
      ParamDef(
        key: 'extram',
        label: 'Extram',
        type: ParamType.choice,
        choices: const ['0', '1', '8'],
        defaultValue: '0',
      ),
      ParamDef(key: 'bank1', label: 'Drive 1', type: ParamType.bank),
      ParamDef(key: 'bank2', label: 'Drive 2', type: ParamType.bank),
    ],
  );

  test('エクスポートしたパッケージからメタデータ・カバー・バンク情報を読み取れる', () async {
    final d88Bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('MAP'.codeUnits),
    ]);
    final sourceRom = File('${tempDir.path}/My Game.d88');
    await sourceRom.writeAsBytes(d88Bytes);
    final coverBytes = Uint8List.fromList([9, 8, 7, 6]);
    await File('${coversDir.path}/orig.png').writeAsBytes(coverBytes);
    final emulator = xm8Emulator();
    final game = Game(
      id: 'g1',
      title: 'My Game',
      romPath: sourceRom.path,
      coverImage: 'orig.png',
      emulatorId: emulator.id,
      publisher: 'Maker "A"',
      genre: 'RPG',
      releaseYear: 1987,
      releaseMonth: 6,
      overview: 'Line1\nLine2 \\ end',
      lastPlayedAt: DateTime.utc(2026, 12, 19, 6, 57, 3),
      params: {'system': 'V1S', 'clock': '8', 'extram': '1'},
    );
    final outputDir = Directory('${tempDir.path}/out');
    await outputDir.create();
    final zipPath = await exportGamePackage(
      game: game,
      emulator: emulator,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );

    final package = await readGamePackage(zipPath);
    expect(package.metadata.schemaVersion, 1);
    expect(package.metadata.title, 'My Game');
    expect(package.metadata.maker, 'Maker "A"');
    expect(package.metadata.genre, 'RPG');
    expect(package.metadata.releaseYear, 1987);
    expect(package.metadata.releaseMonth, 6);
    expect(package.metadata.description, 'Line1\nLine2 \\ end');
    expect(
      package.metadata.lastPlayedAt?.toUtc(),
      DateTime.utc(2026, 12, 19, 6, 57, 3),
    );
    expect(package.metadata.cover, 'cover.png');
    expect(package.metadata.machine.boot, 'n88-v1s');
    expect(package.metadata.machine.clock, 8);
    expect(package.metadata.machine.extram, 1);
    expect(package.coverFileName, 'cover.png');
    expect(package.coverBytes, coverBytes);
    expect(package.d88Banks, hasLength(2));

    final coverImage = await savePackageCover(
      package: package,
      coversDirectory: coversDir,
    );
    expect(coverImage, endsWith('.png'));
    expect(
      await File('${coversDir.path}/$coverImage').readAsBytes(),
      coverBytes,
    );
    expect(await File(zipPath).exists(), isTrue);

    final params = buildImportParams(package: package, emulator: emulator);
    expect(params, {
      'system': 'V1S',
      'clock': '8',
      'extram': '1',
      'bank1': '0',
      'bank2': '1',
    });
  });

  test('D88 以外のゲームファイルを含むパッケージも登録できる', () async {
    final bytes = Uint8List.fromList(List.generate(256, (i) => i));
    final sourceRom = File('${tempDir.path}/My Game.7z');
    await sourceRom.writeAsBytes(bytes);
    final outputDir = Directory('${tempDir.path}/out');
    await outputDir.create();
    final plainEmulator = Emulator(
      id: 'xm8',
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final game = Game(
      id: 'g1',
      title: 'Archive Game',
      romPath: sourceRom.path,
      emulatorId: 'xm8',
    );
    final zipPath = await exportGamePackage(
      game: game,
      emulator: plainEmulator,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );

    final package = await readGamePackage(zipPath);
    expect(package.metadata.title, 'Archive Game');
    expect(package.coverFileName, isNull);
    expect(package.coverBytes, isNull);
    expect(package.d88Banks, isNull);
    expect(
      await savePackageCover(package: package, coversDirectory: coversDir),
      isNull,
    );

    final params = buildImportParams(package: package, emulator: plainEmulator);
    expect(params, isEmpty);
  });

  test(
    '[machine] を system / boot / clock / extram の宣言に合わせて変換し、選択肢外は設定しない',
    () async {
      final d88Bytes = _buildBankHeader('SYSTEM'.codeUnits);
      final zipFile = File('${tempDir.path}/p.zip');
      await zipFile.writeAsBytes(
        _metaZip(
          'schemaVersion = 1\n'
          'title = "Machine"\n'
          '\n'
          '[machine]\n'
          'boot = "n-basic"\n'
          'clock = 4\n'
          'extram = 8\n',
          extraEntries: {'game.d88': d88Bytes},
        ),
      );
      final package = await readGamePackage(zipFile.path);

      final choicesEmulator = Emulator(
        id: 'e1',
        name: 'E1',
        executable: '/bin/echo',
        arguments: '{system} {clock} {extram}',
        paramDefs: [
          ParamDef(
            key: 'system',
            label: 'System',
            type: ParamType.choice,
            choices: const ['N', 'V2'],
          ),
          ParamDef(
            key: 'clock',
            label: 'Clock',
            type: ParamType.choice,
            choices: const ['8'],
          ),
          ParamDef(key: 'extram', label: 'Extram', type: ParamType.text),
          ParamDef(key: 'boot', label: 'Boot', type: ParamType.text),
        ],
      );
      final params = buildImportParams(
        package: package,
        emulator: choicesEmulator,
      );
      expect(params, {'system': 'N', 'extram': '8', 'boot': 'n-basic'});

      // 宣言していないエミュレータには何も設定しない。
      final plainEmulator = Emulator(
        id: 'e2',
        name: 'Plain',
        executable: '/bin/echo',
        arguments: '{rom}',
      );
      expect(
        buildImportParams(package: package, emulator: plainEmulator),
        isEmpty,
      );
    },
  );

  test('コメント・未知キー・エスケープ・リテラル文字列を読み取れる', () async {
    final zipFile = File('${tempDir.path}/p.zip');
    await zipFile.writeAsBytes(
      _metaZip(
        'reserved = "ignored"\n'
        'schemaVersion = 1 # version\n'
        "title = 'Literal Title'\n"
        'maker = "A\\tB\\u3042"\n'
        'releaseYear = 1_985\n'
        'unknownSection = true\n'
        '\n'
        '[machine]\n'
        'boot = "unknown-boot"\n'
        'clock = 16\n'
        'extram = 2\n'
        'futureOption = "x"\n',
        extraEntries: {
          'game.7z': Uint8List.fromList([1, 2, 3]),
        },
      ),
    );
    final package = await readGamePackage(zipFile.path);
    expect(package.metadata.title, 'Literal Title');
    expect(package.metadata.maker, 'A\tBあ');
    expect(package.metadata.releaseYear, 1985);
    expect(package.metadata.machine.boot, isNull);
    expect(package.metadata.machine.clock, isNull);
    expect(package.metadata.machine.extram, isNull);
  });

  test('存在しないファイル・ZIP でないファイルは失敗する', () async {
    await _expectImportFailure(
      () => readGamePackage('${tempDir.path}/missing.zip'),
      PackageImportFailureReason.fileNotFound,
    );

    final notZip = File('${tempDir.path}/plain.zip');
    await notZip.writeAsBytes(Uint8List.fromList(List.filled(64, 7)));
    await _expectImportFailure(
      () => readGamePackage(notZip.path),
      PackageImportFailureReason.invalidZip,
    );

    final validZip = File('${tempDir.path}/valid.zip');
    await validZip.writeAsBytes(
      _metaZip(
        _validMeta,
        extraEntries: {
          'g.7z': Uint8List.fromList([1]),
        },
      ),
    );
    final bytes = await validZip.readAsBytes();
    final broken = File('${tempDir.path}/broken.zip');
    await broken.writeAsBytes(bytes.sublist(0, bytes.length - 4));
    await _expectImportFailure(
      () => readGamePackage(broken.path),
      PackageImportFailureReason.invalidZip,
    );

    // CRC を壊したパッケージも拒否する。
    final corrupted = Uint8List.fromList(bytes);
    final data = ByteData.sublistView(corrupted);
    for (var i = 0; i < corrupted.length - 4; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014B50) {
        data.setUint32(i + 16, data.getUint32(i + 16, Endian.little) ^ 0xFF);
        break;
      }
    }
    final badCrc = File('${tempDir.path}/bad_crc.zip');
    await badCrc.writeAsBytes(corrupted);
    await _expectImportFailure(
      () => readGamePackage(badCrc.path),
      PackageImportFailureReason.invalidZip,
    );
  });

  test('meta.toml が無い・不正・未対応スキーマなら失敗する', () async {
    File writeZip(String name, List<ZipEntryData> entries) {
      final file = File('${tempDir.path}/$name.zip');
      file.writeAsBytesSync(buildZip(entries));
      return file;
    }

    final noMeta = writeZip('no_meta', [
      ZipEntryData(name: 'game.7z', bytes: Uint8List.fromList([1, 2])),
    ]);
    await _expectImportFailure(
      () => readGamePackage(noMeta.path),
      PackageImportFailureReason.missingMeta,
    );

    Future<void> expectInvalidMeta(String toml) async {
      final file = File('${tempDir.path}/bad_${toml.hashCode}.zip');
      await file.writeAsBytes(
        _metaZip(
          toml,
          extraEntries: {
            'g.7z': Uint8List.fromList([1]),
          },
        ),
      );
      await _expectImportFailure(
        () => readGamePackage(file.path),
        PackageImportFailureReason.invalidMeta,
      );
    }

    await expectInvalidMeta('this is not toml');
    await expectInvalidMeta('title = "No schema"\n');
    await expectInvalidMeta('schemaVersion = "1"\ntitle = "X"\n');
    await expectInvalidMeta('schemaVersion = 1\n');
    await expectInvalidMeta('schemaVersion = 1\ntitle = "   "\n');
    await expectInvalidMeta('schemaVersion = 1\ntitle = "X"\nmaker = 3\n');
    await expectInvalidMeta(
      'schemaVersion = 1\ntitle = "X"\nreleaseYear = "1985"\n',
    );
    await expectInvalidMeta(
      'schemaVersion = 1\ntitle = "X"\nlastPlayedAt = 123\n',
    );
    await expectInvalidMeta(
      'schemaVersion = 1\ntitle = "X"\nlastPlayedAt = "not-a-date"\n',
    );
    await expectInvalidMeta('schemaVersion = 1\ntitle = "Unclosed\n');
    await expectInvalidMeta(
      'schemaVersion = 1\ntitle = "X"\nreleaseYear = 1985-01-01\n',
    );

    final newer = writeZip('newer', [
      ZipEntryData(
        name: 'meta.toml',
        bytes: Uint8List.fromList(
          utf8.encode('schemaVersion = 2\ntitle = "New"\n'),
        ),
      ),
      ZipEntryData(name: 'g.7z', bytes: Uint8List.fromList([1])),
    ]);
    await _expectImportFailure(
      () => readGamePackage(newer.path),
      PackageImportFailureReason.unsupportedSchemaVersion,
    );
  });

  test('想定外ファイル・ゲームファイルなし・カバーなし・不正 D88 は失敗する', () async {
    final d88 = _buildBankHeader('SYSTEM'.codeUnits);
    File writeZip(String name, Map<String, Uint8List> files) {
      final file = File('${tempDir.path}/$name.zip');
      file.writeAsBytesSync(
        buildZip([
          for (final entry in files.entries)
            ZipEntryData(name: entry.key, bytes: entry.value),
        ]),
      );
      return file;
    }

    Uint8List metaBytes(String text) => Uint8List.fromList(utf8.encode(text));

    final onlyMeta = writeZip('only_meta', {
      'meta.toml': metaBytes(_validMeta),
    });
    await _expectImportFailure(
      () => readGamePackage(onlyMeta.path),
      PackageImportFailureReason.missingGameFile,
    );

    final extra = writeZip('extra', {
      'meta.toml': metaBytes(_validMeta),
      'game.d88': d88,
      'readme.txt': Uint8List.fromList([1]),
    });
    await _expectImportFailure(
      () => readGamePackage(extra.path),
      PackageImportFailureReason.unexpectedFile,
    );

    final duplicate = writeZip('duplicate', {
      'meta.toml': metaBytes(_validMeta),
      'META.TOML': metaBytes(_validMeta),
      'game.d88': d88,
    });
    await _expectImportFailure(
      () => readGamePackage(duplicate.path),
      PackageImportFailureReason.unexpectedFile,
    );

    final missingCover = writeZip('missing_cover', {
      'meta.toml': metaBytes('$_validMeta cover = "cover.png"\n'),
      'game.d88': d88,
    });
    await _expectImportFailure(
      () => readGamePackage(missingCover.path),
      PackageImportFailureReason.missingCover,
    );

    final invalidD88 = writeZip('invalid_d88', {
      'meta.toml': metaBytes(_validMeta),
      'game.d88': Uint8List.fromList(List.filled(64, 0)),
    });
    await _expectImportFailure(
      () => readGamePackage(invalidD88.path),
      PackageImportFailureReason.invalidD88,
    );
  });

  test('安全でないパスを含むパッケージを拒否し、パスをたどって書き出さない', () async {
    Future<void> expectInvalidPath(List<ZipEntryData> entries) async {
      final file = File(
        '${tempDir.path}/unsafe_${entries.length}_${DateTime.now().microsecondsSinceEpoch}.zip',
      );
      await file.writeAsBytes(buildZip(entries));
      await _expectImportFailure(
        () => readGamePackage(file.path),
        PackageImportFailureReason.invalidPath,
      );
    }

    final meta = Uint8List.fromList(utf8.encode(_validMeta));
    final game = Uint8List.fromList([1, 2, 3]);

    await expectInvalidPath([
      ZipEntryData(name: 'meta.toml', bytes: meta),
      ZipEntryData(name: '../evil.7z', bytes: game),
    ]);
    await expectInvalidPath([
      ZipEntryData(name: 'meta.toml', bytes: meta),
      ZipEntryData(name: '/abs/evil.7z', bytes: game),
    ]);
    await expectInvalidPath([
      ZipEntryData(name: 'meta.toml', bytes: meta),
      ZipEntryData(name: 'sub\\evil.7z', bytes: game),
    ]);
    await expectInvalidPath([
      ZipEntryData(name: 'meta.toml', bytes: meta),
      ZipEntryData(name: '../', bytes: Uint8List(0)),
    ]);
  });

  test('安全なディレクトリエントリは無視して読み取れる', () async {
    final file = File('${tempDir.path}/safe_dir.zip');
    await file.writeAsBytes(
      buildZip([
        ZipEntryData(name: 'folder/', bytes: Uint8List(0)),
        ZipEntryData(
          name: 'meta.toml',
          bytes: Uint8List.fromList(utf8.encode(_validMeta)),
        ),
        ZipEntryData(name: 'game.7z', bytes: Uint8List.fromList([1, 2, 3])),
      ]),
    );
    final package = await readGamePackage(file.path);
    expect(package.metadata.title, 'Test');
    expect(package.d88Banks, isNull);
  });

  test('ドラッグ&ドロップ判定はルートに meta.toml がある ZIP だけをパッケージとみなす', () async {
    final packageFile = File('${tempDir.path}/package.zip');
    await packageFile.writeAsBytes(
      _metaZip(
        _validMeta,
        extraEntries: {'game.d88': _buildBankHeader('S'.codeUnits)},
      ),
    );
    expect(await isGamePackageFile(packageFile.path), isTrue);

    final plainZip = File('${tempDir.path}/plain_data.zip');
    await plainZip.writeAsBytes(
      buildZip([
        ZipEntryData(name: 'readme.txt', bytes: Uint8List.fromList([1])),
      ]),
    );
    expect(await isGamePackageFile(plainZip.path), isFalse);

    final nestedMeta = File('${tempDir.path}/nested.zip');
    await nestedMeta.writeAsBytes(
      buildZip([
        ZipEntryData(
          name: 'sub/meta.toml',
          bytes: Uint8List.fromList(utf8.encode(_validMeta)),
        ),
      ]),
    );
    expect(await isGamePackageFile(nestedMeta.path), isFalse);

    final notZip = File('${tempDir.path}/game.d88');
    await notZip.writeAsBytes(Uint8List.fromList([1, 2, 3]));
    expect(await isGamePackageFile(notZip.path), isFalse);
    expect(await isGamePackageFile('${tempDir.path}/missing.zip'), isFalse);
  });

  test('インポート途中で失敗したときは書き出したカバーだけを消し、元の ZIP は残す', () async {
    final zipFile = File('${tempDir.path}/p.zip');
    await zipFile.writeAsBytes(
      _metaZip(
        '$_validMeta cover = "cover.png"\n',
        extraEntries: {
          'game.d88': _buildBankHeader('SYSTEM'.codeUnits),
          'cover.png': Uint8List.fromList([1, 2, 3]),
        },
      ),
    );
    final package = await readGamePackage(zipFile.path);
    final coverImage = await savePackageCover(
      package: package,
      coversDirectory: coversDir,
    );
    final coverFile = File('${coversDir.path}/$coverImage');
    expect(await coverFile.exists(), isTrue);

    await discardPackageCover(
      coverImage: coverImage,
      coversDirectory: coversDir,
    );
    expect(await coverFile.exists(), isFalse);
    expect(await zipFile.exists(), isTrue);
    expect(await zipFile.readAsBytes(), isNotEmpty);
  });
}
