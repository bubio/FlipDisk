import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// ZIP に格納する 1 ファイル分のデータ。
class ZipEntryData {
  const ZipEntryData({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// 最小限の ZIP ライター（store / deflate のみ、ZIP64 非対応）。
/// ゲームパッケージ（`meta.toml` / カバー画像 / ゲームファイル）の生成に使う。
Uint8List buildZip(List<ZipEntryData> entries, {DateTime? timestamp}) {
  if (entries.length > 0xFFFF) {
    throw ArgumentError('ZIP entries exceed 65535');
  }
  final time = timestamp ?? DateTime.now();
  final dosTime = (time.hour << 11) | (time.minute << 5) | (time.second ~/ 2);
  final year = time.year.clamp(1980, 2107);
  final dosDate = ((year - 1980) << 9) | (time.month << 5) | time.day;

  final out = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;

  for (final entry in entries) {
    final encodedName = Uint8List.fromList(utf8.encode(entry.name));

    final crc = crc32(entry.bytes);
    final uncompressedSize = entry.bytes.length;
    final deflated = Uint8List.fromList(
      ZLibEncoder(raw: true, level: 6).convert(entry.bytes),
    );
    final useDeflate = deflated.length < uncompressedSize;
    final data = useDeflate ? deflated : entry.bytes;
    final method = useDeflate ? 8 : 0;

    if (offset > 0xFFFFFFFF ||
        data.length > 0xFFFFFFFF ||
        uncompressedSize > 0xFFFFFFFF) {
      throw ArgumentError('ZIP64 is not supported');
    }

    final localHeader = ByteData(30);
    localHeader.setUint32(0, 0x04034B50, Endian.little);
    localHeader.setUint16(4, 20, Endian.little); // version needed
    localHeader.setUint16(6, 0x0800, Endian.little); // UTF-8 names
    localHeader.setUint16(8, method, Endian.little);
    localHeader.setUint16(10, dosTime, Endian.little);
    localHeader.setUint16(12, dosDate, Endian.little);
    localHeader.setUint32(14, crc, Endian.little);
    localHeader.setUint32(18, data.length, Endian.little);
    localHeader.setUint32(22, uncompressedSize, Endian.little);
    localHeader.setUint16(26, encodedName.length, Endian.little);
    localHeader.setUint16(28, 0, Endian.little);

    out.add(localHeader.buffer.asUint8List());
    out.add(encodedName);
    out.add(data);

    final centralHeader = ByteData(46);
    centralHeader.setUint32(0, 0x02014B50, Endian.little);
    centralHeader.setUint16(4, 20, Endian.little); // version made by
    centralHeader.setUint16(6, 20, Endian.little); // version needed
    centralHeader.setUint16(8, 0x0800, Endian.little); // UTF-8 names
    centralHeader.setUint16(10, method, Endian.little);
    centralHeader.setUint16(12, dosTime, Endian.little);
    centralHeader.setUint16(14, dosDate, Endian.little);
    centralHeader.setUint32(16, crc, Endian.little);
    centralHeader.setUint32(20, data.length, Endian.little);
    centralHeader.setUint32(24, uncompressedSize, Endian.little);
    centralHeader.setUint16(28, encodedName.length, Endian.little);
    centralHeader.setUint16(30, 0, Endian.little); // extra length
    centralHeader.setUint16(32, 0, Endian.little); // comment length
    centralHeader.setUint16(34, 0, Endian.little); // disk number start
    centralHeader.setUint16(36, 0, Endian.little); // internal attrs
    centralHeader.setUint32(38, 0, Endian.little); // external attrs
    centralHeader.setUint32(42, offset, Endian.little);
    central.add(centralHeader.buffer.asUint8List());
    central.add(encodedName);

    offset += 30 + encodedName.length + data.length;
  }

  final centralOffset = offset;
  final centralBytes = central.takeBytes();
  if (centralOffset + centralBytes.length > 0xFFFFFFFF) {
    throw ArgumentError('ZIP64 is not supported');
  }
  out.add(centralBytes);

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054B50, Endian.little);
  eocd.setUint16(4, 0, Endian.little); // disk number
  eocd.setUint16(6, 0, Endian.little); // central dir disk
  eocd.setUint16(8, entries.length, Endian.little);
  eocd.setUint16(10, entries.length, Endian.little);
  eocd.setUint32(12, centralBytes.length, Endian.little);
  eocd.setUint32(16, centralOffset, Endian.little);
  eocd.setUint16(20, 0, Endian.little); // comment length
  out.add(eocd.buffer.asUint8List());

  return out.takeBytes();
}

final _crcTable = _makeCrcTable();

Uint32List _makeCrcTable() {
  final table = Uint32List(256);
  for (var i = 0; i < 256; i++) {
    var c = i;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[i] = c;
  }
  return table;
}

/// 標準的な CRC-32（IEEE 802.3）。
int crc32(Uint8List bytes, [int start = 0, int? end]) {
  final stop = end ?? bytes.length;
  var crc = 0xFFFFFFFF;
  for (var i = start; i < stop; i++) {
    crc = _crcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
