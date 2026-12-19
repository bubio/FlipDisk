import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/package_export.dart';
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

/// テスト用の最小 ZIP リーダー（中央ディレクトリを辿って展開する）。
Map<String, Uint8List> _readZip(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final eocd = bytes.length - 22;
  expect(data.getUint32(eocd, Endian.little), 0x06054B50);
  final count = data.getUint16(eocd + 10, Endian.little);
  final centralOffset = data.getUint32(eocd + 16, Endian.little);

  final entries = <String, Uint8List>{};
  var pos = centralOffset;
  for (var i = 0; i < count; i++) {
    expect(data.getUint32(pos, Endian.little), 0x02014B50);
    final method = data.getUint16(pos + 10, Endian.little);
    final compressedSize = data.getUint32(pos + 20, Endian.little);
    final uncompressedSize = data.getUint32(pos + 24, Endian.little);
    final nameLength = data.getUint16(pos + 28, Endian.little);
    final extraLength = data.getUint16(pos + 30, Endian.little);
    final commentLength = data.getUint16(pos + 32, Endian.little);
    final localOffset = data.getUint32(pos + 42, Endian.little);
    final name = utf8.decode(bytes.sublist(pos + 46, pos + 46 + nameLength));

    expect(data.getUint32(localOffset, Endian.little), 0x04034B50);
    final localNameLength = data.getUint16(localOffset + 26, Endian.little);
    final localExtraLength = data.getUint16(localOffset + 28, Endian.little);
    final dataStart = localOffset + 30 + localNameLength + localExtraLength;
    final compressed = bytes.sublist(dataStart, dataStart + compressedSize);
    final uncompressed = method == 8
        ? Uint8List.fromList(ZLibDecoder(raw: true).convert(compressed))
        : Uint8List.fromList(compressed);
    expect(uncompressed.length, uncompressedSize);
    entries[name] = uncompressed;
    pos += 46 + nameLength + extraLength + commentLength;
  }
  return entries;
}

void main() {
  late Directory tempDir;
  late Directory coversDir;
  late Directory outputDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_export_test_');
    coversDir = Directory('${tempDir.path}/covers');
    outputDir = Directory('${tempDir.path}/out');
    await coversDir.create();
    await outputDir.create();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('D88 とメタデータ・カバー・machine を 1 つの ZIP に書き出す', () async {
    final d88Bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('MAP'.codeUnits),
    ]);
    final romFile = File('${tempDir.path}/original.d88');
    await romFile.writeAsBytes(d88Bytes);
    final coverBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
    await File('${coversDir.path}/cover_me.png').writeAsBytes(coverBytes);

    final emulator = Emulator(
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
          choices: const ['4', '8', '8H'],
          defaultValue: '4',
        ),
        ParamDef(
          key: 'extram',
          label: 'Extram',
          type: ParamType.choice,
          choices: const ['0', '1', '8'],
          defaultValue: '0',
        ),
      ],
    );
    final game = Game(
      id: 'g1',
      title: 'My Game',
      romPath: romFile.path,
      coverImage: 'cover_me.png',
      emulatorId: emulator.id,
      publisher: 'Publisher "X"',
      genre: 'RPG',
      releaseYear: 1987,
      releaseMonth: 6,
      overview: 'Line1\nLine2 \\ end',
      lastPlayedAt: DateTime.utc(2026, 12, 19, 6, 57, 3),
      params: {'system': 'V1S', 'clock': '8', 'extram': '1'},
    );

    final outputPath = await exportGamePackage(
      game: game,
      emulator: emulator,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
      timestamp: DateTime(2020, 1, 2, 3, 4, 6),
    );

    expect(outputPath, '${outputDir.path}/My Game.zip');
    final entries = _readZip(await File(outputPath).readAsBytes());
    expect(entries.keys, ['meta.toml', 'cover.png', 'original.d88']);
    expect(entries['original.d88'], d88Bytes);
    expect(entries['cover.png'], coverBytes);
    expect(
      utf8.decode(entries['meta.toml']!),
      'schemaVersion = 1\n'
      'title = "My Game"\n'
      'maker = "Publisher \\"X\\""\n'
      'releaseYear = 1987\n'
      'releaseMonth = 6\n'
      'genre = "RPG"\n'
      'description = "Line1\\nLine2 \\\\ end"\n'
      'lastPlayedAt = "2026-12-19T06:57:03.000Z"\n'
      'cover = "cover.png"\n'
      '\n'
      '[machine]\n'
      'boot = "n88-v1s"\n'
      'clock = 8\n'
      'extram = 1\n',
    );
  });

  test('M3U の複数 D88 を記載順に連結して 1 ファイルにする', () async {
    final firstBytes = _buildBankHeader('DISK A'.codeUnits);
    final secondBytes = _buildBankHeader('DISK B'.codeUnits);
    await File('${tempDir.path}/first.d88').writeAsBytes(firstBytes);
    final secondFile = File('${tempDir.path}/second.d88');
    await secondFile.writeAsBytes(secondBytes);
    final m3u = File('${tempDir.path}/Multi Disk.m3u');
    await m3u.writeAsString(
      '#EXTM3U\n'
      'first.d88\n'
      '\n'
      '${secondFile.path}\n',
    );

    final game = Game(
      id: 'g1',
      title: 'Multi Disk',
      romPath: m3u.path,
      emulatorId: 'e1',
    );
    final outputPath = await exportGamePackage(
      game: game,
      emulator: null,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );

    final entries = _readZip(await File(outputPath).readAsBytes());
    expect(entries.keys, ['meta.toml', 'Multi Disk.d88']);
    expect(entries['Multi Disk.d88'], [...firstBytes, ...secondBytes]);
    expect(
      utf8.decode(entries['meta.toml']!),
      'schemaVersion = 1\ntitle = "Multi Disk"\n',
    );
  });

  test('machine は paramDefs の既定値からも推定し、未知の値は無視する', () {
    final emulator = Emulator(
      id: 'e1',
      name: 'E',
      executable: '/bin/echo',
      arguments: '{rom}',
      paramDefs: [
        ParamDef(
          key: 'system',
          label: 'BASIC',
          type: ParamType.choice,
          choices: const ['V1H', 'V2'],
          defaultValue: 'V1H',
        ),
        ParamDef(
          key: 'clock',
          label: 'Clock',
          type: ParamType.choice,
          choices: const ['4', '8H'],
          defaultValue: '8H',
        ),
        ParamDef(key: 'extram', label: 'Extram', type: ParamType.text),
      ],
    );
    final game = Game(
      id: 'g1',
      title: 'Defaults',
      romPath: '/tmp/x.d88',
      emulatorId: 'e1',
      params: const {},
    );

    final toml = buildMetaToml(game: game, emulator: emulator);
    expect(
      toml,
      'schemaVersion = 1\n'
      'title = "Defaults"\n'
      '\n'
      '[machine]\n'
      'boot = "n88-v1h"\n',
    );
  });

  test('同名タイトルは上書きせず連番を付ける', () async {
    final romFile = File('${tempDir.path}/a.d88');
    await romFile.writeAsBytes(_buildBankHeader('A'.codeUnits));
    final game = Game(
      id: 'g1',
      title: 'A/B: C?',
      romPath: romFile.path,
      emulatorId: 'e1',
    );

    final first = await exportGamePackage(
      game: game,
      emulator: null,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );
    final second = await exportGamePackage(
      game: game,
      emulator: null,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );

    expect(first, '${outputDir.path}/A_B_ C_.zip');
    expect(second, '${outputDir.path}/A_B_ C_ (2).zip');
    expect(await File(first).exists(), isTrue);
    expect(await File(second).exists(), isTrue);
  });

  test('D88 以外のゲームファイルはファイル名も内容も変えずに同梱する', () async {
    final bytes = Uint8List.fromList(List.generate(256, (i) => i));
    final romFile = File('${tempDir.path}/My Game.7z');
    await romFile.writeAsBytes(bytes);
    final game = Game(
      id: 'g7z',
      title: 'Archive Game',
      romPath: romFile.path,
      emulatorId: 'e1',
    );

    final outputPath = await exportGamePackage(
      game: game,
      emulator: null,
      coversDir: coversDir,
      outputDirectory: outputDir.path,
    );

    final entries = _readZip(await File(outputPath).readAsBytes());
    expect(entries.keys, ['meta.toml', 'My Game.7z']);
    expect(entries['My Game.7z'], bytes);
    expect(
      utf8.decode(entries['meta.toml']!),
      'schemaVersion = 1\ntitle = "Archive Game"\n',
    );
  });

  test('失敗理由: ファイルなし / 壊れた D88 / 空 M3U / 参照エラー', () async {
    Future<PackageExportFailureReason> failFor(String romPath) async {
      final game = Game(id: 'g', title: 'T', romPath: romPath, emulatorId: 'e');
      try {
        await exportGamePackage(
          game: game,
          emulator: null,
          coversDir: coversDir,
          outputDirectory: outputDir.path,
        );
        fail('should fail');
      } on PackageExportException catch (e) {
        return e.reason;
      }
    }

    expect(
      await failFor('${tempDir.path}/missing.d88'),
      PackageExportFailureReason.romNotFound,
    );

    final broken = File('${tempDir.path}/broken.d88');
    await broken.writeAsBytes([1, 2, 3]);
    expect(await failFor(broken.path), PackageExportFailureReason.invalidD88);

    final emptyM3u = File('${tempDir.path}/empty.m3u');
    await emptyM3u.writeAsString('#EXTM3U\n\n');
    expect(
      await failFor(emptyM3u.path),
      PackageExportFailureReason.emptyPlaylist,
    );

    final missingEntryM3u = File('${tempDir.path}/missing_entry.m3u');
    await missingEntryM3u.writeAsString('nope.d88\n');
    expect(
      await failFor(missingEntryM3u.path),
      PackageExportFailureReason.romNotFound,
    );

    final nonD88M3u = File('${tempDir.path}/non_d88.m3u');
    await nonD88M3u.writeAsString('game.bin\n');
    expect(
      await failFor(nonD88M3u.path),
      PackageExportFailureReason.playlistEntryUnsupported,
    );
  });
}
