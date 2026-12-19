import 'dart:io';
import 'dart:typed_data';

/// D88 ファイル内の 1 バンク（仕様書 §4.7）。
class D88Bank {
  const D88Bank({required this.number, required this.name});

  final int number;
  final String name;
}

const _headerSize = 0x2B0;
const _nameFieldSize = 17;
const _sizeFieldOffset = 0x1C;

/// D88 ファイルのヘッダを走査し、バンク数とバンク名を取得する。
/// ヘッダ部分のみを読み、ファイル全体は読み込まない。
/// 解析に失敗（D88 でない・先頭から壊れている）した場合は null を返す。例外は投げない。
Future<List<D88Bank>?> readD88Banks(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;

  RandomAccessFile? raf;
  try {
    final length = await file.length();
    raf = await file.open();
    final banks = <D88Bank>[];
    var offset = 0;

    while (offset + _headerSize <= length) {
      await raf.setPosition(offset);
      final nameBytes = await raf.read(_nameFieldSize);

      await raf.setPosition(offset + _sizeFieldOffset);
      final sizeBytes = await raf.read(4);
      final size = ByteData.sublistView(Uint8List.fromList(sizeBytes))
          .getUint32(0, Endian.little);

      if (size < _headerSize || offset + size > length) break;

      banks.add(
        D88Bank(number: banks.length, name: _decodeDiskName(nameBytes)),
      );
      offset += size;
    }

    return banks.isEmpty ? null : banks;
  } catch (_) {
    return null;
  } finally {
    await raf?.close();
  }
}

/// メモリ上の D88 バイト列を走査し、バンク数とバンク名を取得する。
/// パッケージのインポート時に、展開する前に D88 として読めるか確認するために使う。
List<D88Bank>? readD88BanksFromBytes(Uint8List bytes) {
  final banks = <D88Bank>[];
  var offset = 0;
  while (offset + _headerSize <= bytes.length) {
    final nameBytes = bytes.sublist(offset, offset + _nameFieldSize);
    final size = ByteData.sublistView(bytes)
        .getUint32(offset + _sizeFieldOffset, Endian.little);
    if (size < _headerSize || offset + size > bytes.length) break;
    banks.add(D88Bank(number: banks.length, name: _decodeDiskName(nameBytes)));
    offset += size;
  }
  return banks.isEmpty ? null : banks;
}

/// D88 のディスク名（Shift_JIS）をデコードする（→ §3 注意点 11）。
/// ASCII はそのまま、半角カナ（0xA1–0xDF）は U+FF61–FF9F へ変換し、
/// それ以外（2 バイト文字の先行バイトも含む）は `?` に置換する。
/// 制御文字・NUL 以降は捨てる。
String _decodeDiskName(List<int> bytes) {
  final buffer = StringBuffer();
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b < 0x20 || b == 0x7F) break;
    if (b <= 0x7E) {
      buffer.writeCharCode(b);
      i += 1;
    } else if (b >= 0xA1 && b <= 0xDF) {
      buffer.writeCharCode(b + 0xFEC0);
      i += 1;
    } else if ((b >= 0x81 && b <= 0x9F) || (b >= 0xE0 && b <= 0xEF)) {
      buffer.write('?');
      i += 2;
    } else {
      buffer.write('?');
      i += 1;
    }
  }
  return buffer.toString();
}
