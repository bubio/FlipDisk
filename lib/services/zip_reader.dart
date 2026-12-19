import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'zip_writer.dart';

/// ZIP 内の 1 ファイル分の展開済みデータ。
class ZipArchiveEntry {
  const ZipArchiveEntry({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// ZIP として読めない（壊れている・未対応方式・暗号化など）ときの例外。
class ZipReaderException implements Exception {
  const ZipReaderException([this.message]);

  final String? message;

  @override
  String toString() => 'ZipReaderException(${message ?? ''})';
}

/// 素直な ZIP（store / deflate、ZIP64 なし）をメモリ上で展開する。
/// ゲームパッケージのインポートで使う。暗号化・未対応圧縮・CRC 不一致は拒否する。
List<ZipArchiveEntry> readZipArchive(Uint8List bytes) {
  if (bytes.length < 22) {
    throw const ZipReaderException('too small');
  }
  final data = ByteData.sublistView(bytes);

  final eocd = _findEndOfCentralDirectory(bytes, data);
  if (eocd == null) {
    throw const ZipReaderException('end of central directory not found');
  }
  final diskNumber = data.getUint16(eocd + 4, Endian.little);
  final centralDisk = data.getUint16(eocd + 6, Endian.little);
  final entriesOnDisk = data.getUint16(eocd + 8, Endian.little);
  final totalEntries = data.getUint16(eocd + 10, Endian.little);
  final centralSize = data.getUint32(eocd + 12, Endian.little);
  final centralOffset = data.getUint32(eocd + 16, Endian.little);
  if (diskNumber != 0 ||
      centralDisk != 0 ||
      entriesOnDisk != totalEntries ||
      totalEntries == 0xFFFF ||
      centralSize == 0xFFFFFFFF ||
      centralOffset == 0xFFFFFFFF) {
    throw const ZipReaderException('unsupported zip layout');
  }
  if (centralOffset + centralSize > bytes.length ||
      centralOffset + centralSize > eocd) {
    throw const ZipReaderException('central directory out of range');
  }

  final entries = <ZipArchiveEntry>[];
  var pos = centralOffset;
  for (var i = 0; i < totalEntries; i++) {
    if (pos + 46 > bytes.length ||
        data.getUint32(pos, Endian.little) != 0x02014B50) {
      throw const ZipReaderException('invalid central directory');
    }
    final flags = data.getUint16(pos + 8, Endian.little);
    final method = data.getUint16(pos + 10, Endian.little);
    final expectedCrc = data.getUint32(pos + 16, Endian.little);
    final compressedSize = data.getUint32(pos + 20, Endian.little);
    final uncompressedSize = data.getUint32(pos + 24, Endian.little);
    final nameLength = data.getUint16(pos + 28, Endian.little);
    final extraLength = data.getUint16(pos + 30, Endian.little);
    final commentLength = data.getUint16(pos + 32, Endian.little);
    final localOffset = data.getUint32(pos + 42, Endian.little);
    final recordEnd = pos + 46 + nameLength + extraLength + commentLength;
    if (recordEnd > bytes.length ||
        compressedSize == 0xFFFFFFFF ||
        uncompressedSize == 0xFFFFFFFF ||
        localOffset == 0xFFFFFFFF) {
      throw const ZipReaderException('invalid central entry');
    }
    final name = utf8.decode(
      bytes.sublist(pos + 46, pos + 46 + nameLength),
      allowMalformed: true,
    );
    pos = recordEnd;

    if (flags & 0x1 != 0) {
      throw const ZipReaderException('encrypted entry');
    }
    if (method != 0 && method != 8) {
      throw const ZipReaderException('unsupported compression');
    }
    if (localOffset + 30 > bytes.length ||
        data.getUint32(localOffset, Endian.little) != 0x04034B50) {
      throw const ZipReaderException('invalid local header');
    }
    final localNameLength = data.getUint16(localOffset + 26, Endian.little);
    final localExtraLength = data.getUint16(localOffset + 28, Endian.little);
    final dataStart = localOffset + 30 + localNameLength + localExtraLength;
    if (dataStart + compressedSize > bytes.length) {
      throw const ZipReaderException('entry data out of range');
    }
    final compressed = bytes.sublist(dataStart, dataStart + compressedSize);
    Uint8List contents;
    if (method == 0) {
      contents = Uint8List.fromList(compressed);
    } else {
      try {
        contents = Uint8List.fromList(
          ZLibDecoder(raw: true).convert(compressed),
        );
      } catch (_) {
        throw const ZipReaderException('invalid deflate data');
      }
    }
    if (contents.length != uncompressedSize) {
      throw const ZipReaderException('uncompressed size mismatch');
    }
    if (crc32(contents) != expectedCrc) {
      throw const ZipReaderException('crc mismatch');
    }
    entries.add(ZipArchiveEntry(name: name, bytes: contents));
  }
  return entries;
}

int? _findEndOfCentralDirectory(Uint8List bytes, ByteData data) {
  final min = bytes.length - 22 - 0xFFFF < 0 ? 0 : bytes.length - 22 - 0xFFFF;
  for (var i = bytes.length - 22; i >= min; i--) {
    if (data.getUint32(i, Endian.little) != 0x06054B50) continue;
    final commentLength = data.getUint16(i + 20, Endian.little);
    if (i + 22 + commentLength == bytes.length) return i;
  }
  return null;
}

/// ZIP の中央ディレクトリだけを読み、ルートに [entryName] があるか確認する。
/// ドラッグ&ドロップされた `.zip` がゲームパッケージかどうかの判定に使う
/// （ゲームファイルとしての ZIP は中身を展開せず通常の登録へ回す）。
Future<bool> zipContainsRootEntry(String path, String entryName) async {
  final file = File(path);
  if (!await file.exists()) return false;
  RandomAccessFile? raf;
  try {
    raf = await file.open();
    final length = await raf.length();
    if (length < 22) return false;

    final tailSize = length < 22 + 0xFFFF ? length : 22 + 0xFFFF;
    await raf.setPosition(length - tailSize);
    final tail = await raf.read(tailSize);
    final tailData = ByteData.sublistView(tail);
    int? eocd;
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tailData.getUint32(i, Endian.little) != 0x06054B50) continue;
      final commentLength = tailData.getUint16(i + 20, Endian.little);
      if (i + 22 + commentLength == tail.length) {
        eocd = i;
        break;
      }
    }
    if (eocd == null) return false;
    final totalEntries = tailData.getUint16(eocd + 10, Endian.little);
    final centralSize = tailData.getUint32(eocd + 12, Endian.little);
    final centralOffset = tailData.getUint32(eocd + 16, Endian.little);
    if (totalEntries == 0xFFFF ||
        centralSize == 0xFFFFFFFF ||
        centralOffset == 0xFFFFFFFF ||
        centralOffset + centralSize > length) {
      return false;
    }

    await raf.setPosition(centralOffset);
    final central = await raf.read(centralSize);
    if (central.length != centralSize) return false;
    final centralData = ByteData.sublistView(central);
    final expected = entryName.toLowerCase();
    var pos = 0;
    for (var i = 0; i < totalEntries; i++) {
      if (pos + 46 > central.length ||
          centralData.getUint32(pos, Endian.little) != 0x02014B50) {
        return false;
      }
      final nameLength = centralData.getUint16(pos + 28, Endian.little);
      final extraLength = centralData.getUint16(pos + 30, Endian.little);
      final commentLength = centralData.getUint16(pos + 32, Endian.little);
      final recordEnd = pos + 46 + nameLength + extraLength + commentLength;
      if (recordEnd > central.length) return false;
      final name = utf8.decode(
        central.sublist(pos + 46, pos + 46 + nameLength),
        allowMalformed: true,
      );
      if (name.toLowerCase() == expected) return true;
      pos = recordEnd;
    }
    return false;
  } catch (_) {
    return false;
  } finally {
    await raf?.close();
  }
}
