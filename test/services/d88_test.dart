import 'dart:io';
import 'dart:typed_data';

import 'package:flipdisk/services/d88.dart';
import 'package:flutter_test/flutter_test.dart';

const _headerSize = 0x2B0;

/// 1 バンク分のヘッダ（0x2B0 バイト）を組み立てる。
/// [size] を指定しない場合はヘッダのみのバンク（ヘッダ = バンク全体）とする。
Uint8List _buildBankHeader(List<int> nameBytes, {int? size}) {
  final header = Uint8List(_headerSize);
  for (var i = 0; i < nameBytes.length && i < 17; i++) {
    header[i] = nameBytes[i];
  }
  final byteData = ByteData.sublistView(header);
  byteData.setUint32(0x1C, size ?? _headerSize, Endian.little);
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

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_d88_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<String> writeFile(String name, List<int> bytes) async {
    final file = File('${tempDir.path}/$name');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  test('1 バンクでバンク数と名前が取れる', () async {
    final bytes = _buildBankHeader('SYSTEM'.codeUnits);
    final path = await writeFile('one.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNotNull);
    expect(banks!.length, 1);
    expect(banks[0].number, 0);
    expect(banks[0].name, 'SYSTEM');
  });

  test('2 バンクでバンク数と名前が取れる', () async {
    final bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('MAP'.codeUnits),
    ]);
    final path = await writeFile('two.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNotNull);
    expect(banks!.length, 2);
    expect(banks[0].name, 'SYSTEM');
    expect(banks[1].name, 'MAP');
  });

  test('7 バンクでバンク数と名前が取れる', () async {
    final names = List.generate(7, (i) => 'DISK $i');
    final bytes = _concatBanks(
      names.map((n) => _buildBankHeader(n.codeUnits)).toList(),
    );
    final path = await writeFile('seven.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNotNull);
    expect(banks!.length, 7);
    for (var i = 0; i < 7; i++) {
      expect(banks[i].number, i);
      expect(banks[i].name, names[i]);
    }
  });

  test('ASCII 名がそのままデコードされる', () async {
    final bytes = _buildBankHeader('DISK 1'.codeUnits);
    final path = await writeFile('ascii.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks![0].name, 'DISK 1');
  });

  test('半角カナ名がデコードされる', () async {
    const kanaByte = 0xB1;
    final bytes = _buildBankHeader([kanaByte]);
    final path = await writeFile('kana.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks![0].name, String.fromCharCode(kanaByte + 0xFEC0));
  });

  test('2 バイト文字混じり名は ? に置換される', () async {
    // 'SYS' + Shift_JIS 2バイト文字（先行バイト 0x82) + 'A'
    final bytes = _buildBankHeader([
      ...'SYS'.codeUnits,
      0x82,
      0x60,
      ...'A'.codeUnits,
    ]);
    final path = await writeFile('mixed.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks![0].name, 'SYS?A');
  });

  test('サイズフィールドが 0 の壊れヘッダで取得済みバンクまで返す', () async {
    final bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('BROKEN'.codeUnits, size: 0),
    ]);
    final path = await writeFile('broken_size_zero.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNotNull);
    expect(banks!.length, 1);
    expect(banks[0].name, 'SYSTEM');
  });

  test('ファイル末尾を超えるサイズの壊れヘッダで取得済みバンクまで返す', () async {
    final bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('BROKEN'.codeUnits, size: _headerSize * 100),
    ]);
    final path = await writeFile('broken_size_overflow.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNotNull);
    expect(banks!.length, 1);
    expect(banks[0].name, 'SYSTEM');
  });

  test('先頭から壊れている場合は null を返す', () async {
    final bytes = _buildBankHeader('BROKEN'.codeUnits, size: 0);
    final path = await writeFile('broken_first.d88', bytes);

    final banks = await readD88Banks(path);

    expect(banks, isNull);
  });

  test('D88 ですらないファイル（サイズ 100 バイト等）で null', () async {
    final path = await writeFile('notd88.bin', Uint8List(100));

    final banks = await readD88Banks(path);

    expect(banks, isNull);
  });

  test('ファイルが存在しない場合は null', () async {
    final banks = await readD88Banks('${tempDir.path}/nonexistent.d88');

    expect(banks, isNull);
  });
}
