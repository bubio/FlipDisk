import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../models/emulator.dart';
import '../models/param_def.dart';
import 'd88.dart';
import 'zip_reader.dart';

/// ゲームパッケージのインポートに失敗した理由。
enum PackageImportFailureReason {
  fileNotFound,
  invalidZip,
  missingMeta,
  invalidMeta,
  unsupportedSchemaVersion,
  invalidPath,
  missingGameFile,
  unexpectedFile,
  missingCover,
  invalidD88,
  outputWriteFailed,
  alreadyRegistered,
}

/// インポート失敗。UI 側で理由とパスを表示する。
class PackageImportException implements Exception {
  const PackageImportException(this.reason, [this.path]);

  final PackageImportFailureReason reason;
  final String? path;

  @override
  String toString() => 'PackageImportException(${reason.name}, $path)';
}

/// `meta.toml` の `[machine]` 相当。未知の値は読み込み時に無視する。
class PackageMachine {
  const PackageMachine({this.boot, this.clock, this.extram});

  final String? boot;
  final int? clock;
  final int? extram;
}

/// `meta.toml` から読み取ったメタデータ。
class PackageMetadata {
  const PackageMetadata({
    required this.schemaVersion,
    required this.title,
    this.maker,
    this.releaseYear,
    this.releaseMonth,
    this.genre,
    this.description,
    this.lastPlayedAt,
    this.cover,
    this.machine = const PackageMachine(),
  });

  final int schemaVersion;
  final String title;
  final String? maker;
  final int? releaseYear;
  final int? releaseMonth;
  final String? genre;
  final String? description;
  final DateTime? lastPlayedAt;
  final String? cover;
  final PackageMachine machine;
}

/// 1 つのゲームパッケージ（ZIP）の中身。
/// ゲーム本体は元の ZIP ファイルをそのまま登録するため、ここではメタデータと
/// カバー画像、D88 バンク情報だけを保持する。
class GamePackage {
  const GamePackage({
    required this.metadata,
    this.coverFileName,
    this.coverBytes,
    this.d88Banks,
  });

  final PackageMetadata metadata;
  final String? coverFileName;
  final Uint8List? coverBytes;

  /// 同梱ゲームファイルが D88 のときのバンク一覧。
  final List<D88Bank>? d88Banks;
}

const _supportedSchemaVersion = 1;
const _bootValues = {'n88-v2', 'n88-v1h', 'n88-v1s', 'n-basic'};
const _knownTomlKeys = {
  'schemaVersion',
  'title',
  'maker',
  'releaseYear',
  'releaseMonth',
  'genre',
  'description',
  'lastPlayedAt',
  'cover',
  'machine.boot',
  'machine.clock',
  'machine.extram',
};

/// パッケージを読み、`meta.toml` と同梱ファイルを検証して返す。
/// ファイルの書き出しは行わない（ゲーム本体は元の ZIP をそのまま使う）。
Future<GamePackage> readGamePackage(String packagePath) async {
  final file = File(packagePath);
  if (!await file.exists()) {
    throw PackageImportException(
      PackageImportFailureReason.fileNotFound,
      packagePath,
    );
  }

  Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } on FileSystemException {
    throw PackageImportException(
      PackageImportFailureReason.fileNotFound,
      packagePath,
    );
  }

  List<ZipArchiveEntry> entries;
  try {
    entries = readZipArchive(bytes);
  } on ZipReaderException {
    throw PackageImportException(
      PackageImportFailureReason.invalidZip,
      packagePath,
    );
  }

  final fileEntries = <ZipArchiveEntry>[];
  final seenNames = <String>{};
  for (final entry in entries) {
    final name = entry.name;
    // ZIP ツールが作るディレクトリエントリは無視する（展開もしない）。
    if (name.endsWith('/')) {
      if (entry.bytes.isNotEmpty || !_isSafeDirectoryEntry(name)) {
        throw PackageImportException(
          PackageImportFailureReason.invalidPath,
          name,
        );
      }
      continue;
    }
    if (!_isSafeRootFileName(name)) {
      throw PackageImportException(
        PackageImportFailureReason.invalidPath,
        name,
      );
    }
    if (!seenNames.add(name.toLowerCase())) {
      throw PackageImportException(
        PackageImportFailureReason.unexpectedFile,
        name,
      );
    }
    fileEntries.add(entry);
  }

  ZipArchiveEntry? metaEntry;
  for (final entry in fileEntries) {
    if (entry.name.toLowerCase() == 'meta.toml') {
      metaEntry = entry;
      break;
    }
  }
  if (metaEntry == null) {
    throw PackageImportException(
      PackageImportFailureReason.missingMeta,
      packagePath,
    );
  }

  String metaText;
  try {
    metaText = utf8.decode(metaEntry.bytes);
  } on FormatException {
    throw PackageImportException(
      PackageImportFailureReason.invalidMeta,
      metaEntry.name,
    );
  }
  final metadata = _parseMetaToml(metaText, metaEntry.name);

  ZipArchiveEntry? coverEntry;
  final coverName = metadata.cover;
  if (coverName != null) {
    if (!_isSafeRootFileName(coverName) ||
        coverName.toLowerCase() == 'meta.toml') {
      throw PackageImportException(
        PackageImportFailureReason.invalidPath,
        coverName,
      );
    }
    final coverLower = coverName.toLowerCase();
    for (final entry in fileEntries) {
      if (entry.name.toLowerCase() == coverLower) {
        coverEntry = entry;
        break;
      }
    }
    if (coverEntry == null) {
      throw PackageImportException(
        PackageImportFailureReason.missingCover,
        coverName,
      );
    }
  }

  ZipArchiveEntry? gameEntry;
  for (final entry in fileEntries) {
    if (identical(entry, metaEntry) || identical(entry, coverEntry)) continue;
    if (gameEntry != null) {
      throw PackageImportException(
        PackageImportFailureReason.unexpectedFile,
        entry.name,
      );
    }
    gameEntry = entry;
  }
  if (gameEntry == null) {
    throw PackageImportException(
      PackageImportFailureReason.missingGameFile,
      packagePath,
    );
  }
  List<D88Bank>? d88Banks;
  if (_extensionOf(gameEntry.name) == 'd88') {
    d88Banks = readD88BanksFromBytes(gameEntry.bytes);
    if (d88Banks == null) {
      throw PackageImportException(
        PackageImportFailureReason.invalidD88,
        gameEntry.name,
      );
    }
  }

  return GamePackage(
    metadata: metadata,
    coverFileName: coverEntry?.name,
    coverBytes: coverEntry?.bytes,
    d88Banks: d88Banks,
  );
}

/// パッケージに含まれるカバー画像を `covers/` へ書き出し、保存したファイル名を
/// 返す。カバーが無ければ null。ゲーム本体（元の ZIP）はコピーしない。
Future<String?> savePackageCover({
  required GamePackage package,
  required Directory coversDirectory,
}) async {
  final coverBytes = package.coverBytes;
  if (coverBytes == null) return null;
  final id = const Uuid().v4();
  final extension = _coverExtension(package.coverFileName);
  final coverImage = '$id.$extension';
  final coverFile = File('${coversDirectory.path}/$coverImage');
  try {
    await coversDirectory.create(recursive: true);
    await coverFile.writeAsBytes(coverBytes, flush: true);
    return coverImage;
  } catch (_) {
    try {
      if (await coverFile.exists()) await coverFile.delete();
    } on FileSystemException {
      // 後片付けの失敗で元のエラーを隠さない。
    }
    throw PackageImportException(
      PackageImportFailureReason.outputWriteFailed,
      coverFile.path,
    );
  }
}

/// インポート途中で失敗したとき、書き出したカバー画像を片付ける。
Future<void> discardPackageCover({
  required String? coverImage,
  required Directory coversDirectory,
}) async {
  if (coverImage == null) return;
  try {
    final coverFile = File('${coversDirectory.path}/$coverImage');
    if (await coverFile.exists()) await coverFile.delete();
  } on FileSystemException {
    // 後片付けの失敗で元のエラーを隠さない。
  }
}

/// `[machine]` と同梱 D88 のバンク情報から、選んだエミュレータで使う
/// パラメータを組み立てる。エミュレータが宣言していないキーや、
/// 選択肢に無い値は設定しない。
Map<String, String> buildImportParams({
  required GamePackage package,
  required Emulator emulator,
}) {
  final machine = package.metadata.machine;
  final boot = machine.boot;
  final system = _systemForBoot(boot);
  final banks = package.d88Banks;

  final params = <String, String>{};
  var bankIndex = 0;
  for (final def in emulator.paramDefs) {
    if (def.type == ParamType.bank) {
      if (banks != null && bankIndex < banks.length) {
        params[def.key] = banks[bankIndex].number.toString();
      }
      bankIndex++;
      continue;
    }
    String? value;
    if (def.key == 'system') {
      value = system;
    } else if (def.key == 'boot') {
      value = boot;
    } else if (def.key == 'clock') {
      value = machine.clock?.toString();
    } else if (def.key == 'extram') {
      value = machine.extram?.toString();
    }
    if (value != null && _acceptsValue(def, value)) {
      params[def.key] = value;
    }
  }
  return params;
}

/// ドラッグ&ドロップされた `.zip` がゲームパッケージかどうかを判定する。
Future<bool> isGamePackageFile(String path) async {
  if (_extensionOf(path) != 'zip') return false;
  return zipContainsRootEntry(path, 'meta.toml');
}

String? _systemForBoot(String? boot) {
  return switch (boot) {
    'n88-v2' => 'V2',
    'n88-v1h' => 'V1H',
    'n88-v1s' => 'V1S',
    'n-basic' => 'N',
    _ => null,
  };
}

bool _acceptsValue(ParamDef def, String value) {
  if (def.type == ParamType.choice) return def.choices.contains(value);
  return true;
}

PackageMetadata _parseMetaToml(String text, String path) {
  Map<String, Object?> map;
  try {
    map = _parseToml(text);
  } on _TomlParseException {
    throw PackageImportException(PackageImportFailureReason.invalidMeta, path);
  }

  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int) {
    throw PackageImportException(PackageImportFailureReason.invalidMeta, path);
  }
  if (schemaVersion > _supportedSchemaVersion) {
    throw PackageImportException(
      PackageImportFailureReason.unsupportedSchemaVersion,
      path,
    );
  }
  if (schemaVersion != _supportedSchemaVersion) {
    throw PackageImportException(PackageImportFailureReason.invalidMeta, path);
  }

  final titleValue = map['title'];
  if (titleValue is! String || titleValue.trim().isEmpty) {
    throw PackageImportException(PackageImportFailureReason.invalidMeta, path);
  }

  String? optionalString(String key) {
    final value = map[key];
    if (value == null) return null;
    if (value is! String) {
      throw PackageImportException(
        PackageImportFailureReason.invalidMeta,
        path,
      );
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  int? optionalInt(String key) {
    final value = map[key];
    if (value == null) return null;
    if (value is! int) {
      throw PackageImportException(
        PackageImportFailureReason.invalidMeta,
        path,
      );
    }
    return value;
  }

  DateTime? optionalDateTime(String key) {
    final value = map[key];
    if (value == null) return null;
    if (value is! String) {
      throw PackageImportException(
        PackageImportFailureReason.invalidMeta,
        path,
      );
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      throw PackageImportException(
        PackageImportFailureReason.invalidMeta,
        path,
      );
    }
    return parsed.toLocal();
  }

  String? boot;
  final bootValue = map['machine.boot'];
  if (bootValue is String && _bootValues.contains(bootValue)) {
    boot = bootValue;
  }
  int? clock;
  final clockValue = map['machine.clock'];
  if (clockValue is int && (clockValue == 4 || clockValue == 8)) {
    clock = clockValue;
  }
  int? extram;
  final extramValue = map['machine.extram'];
  if (extramValue is int &&
      (extramValue == 0 || extramValue == 1 || extramValue == 8)) {
    extram = extramValue;
  }

  return PackageMetadata(
    schemaVersion: schemaVersion,
    title: titleValue.trim(),
    maker: optionalString('maker'),
    releaseYear: optionalInt('releaseYear'),
    releaseMonth: optionalInt('releaseMonth'),
    genre: optionalString('genre'),
    description: optionalString('description'),
    lastPlayedAt: optionalDateTime('lastPlayedAt'),
    cover: optionalString('cover'),
    machine: PackageMachine(boot: boot, clock: clock, extram: extram),
  );
}

class _TomlParseException implements Exception {
  const _TomlParseException();
}

/// `meta.toml` 用の小さな TOML パーサー。基本文字列・リテラル文字列・整数・
/// 真偽値・`[table]` だけを扱う（FlipDisk が書き出す範囲と手書きの修正を想定）。
Map<String, Object?> _parseToml(String text) {
  final result = <String, Object?>{};
  var section = '';
  final lines = const LineSplitter().convert(text.replaceFirst('\uFEFF', ''));
  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    if (line.startsWith('[')) {
      final header = _stripInlineComment(line).trim();
      if (!header.startsWith('[') || !header.endsWith(']')) {
        throw const _TomlParseException();
      }
      final name = header.substring(1, header.length - 1).trim();
      if (name.isEmpty || name.contains('[') || name.contains(']')) {
        throw const _TomlParseException();
      }
      section = name;
      continue;
    }

    final equals = line.indexOf('=');
    if (equals <= 0) throw const _TomlParseException();
    final key = _parseTomlKey(line.substring(0, equals).trim());
    final fullKey = section.isEmpty ? key : '$section.$key';
    if (!_knownTomlKeys.contains(fullKey)) {
      // 前方互換のため未知キーは無視する。
      continue;
    }
    final rawValue = _stripInlineComment(line.substring(equals + 1)).trim();
    result[fullKey] = _parseTomlValue(rawValue);
  }
  return result;
}

String _parseTomlKey(String raw) {
  if (RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(raw)) return raw;
  if (raw.startsWith('"') || raw.startsWith("'")) {
    final value = _parseTomlValue(raw);
    if (value is String && value.isNotEmpty) return value;
  }
  throw const _TomlParseException();
}

Object? _parseTomlValue(String raw) {
  if (raw.isEmpty) throw const _TomlParseException();
  if (raw.startsWith('"')) return _parseBasicString(raw);
  if (raw.startsWith("'")) return _parseLiteralString(raw);
  if (raw == 'true') return true;
  if (raw == 'false') return false;
  if (RegExp(r'^[+-]?[0-9](?:_?[0-9])*$').hasMatch(raw)) {
    final value = int.tryParse(raw.replaceAll('_', ''));
    if (value == null) throw const _TomlParseException();
    return value;
  }
  throw const _TomlParseException();
}

String _parseBasicString(String raw) {
  final runes = raw.runes.toList();
  if (runes.length < 2 || runes.first != 0x22) {
    throw const _TomlParseException();
  }
  final buffer = StringBuffer();
  var i = 1;
  while (i < runes.length) {
    final rune = runes[i];
    if (rune == 0x22) {
      if (i != runes.length - 1) throw const _TomlParseException();
      return buffer.toString();
    }
    if (rune == 0x5C) {
      i++;
      if (i >= runes.length) throw const _TomlParseException();
      final escape = runes[i];
      if (escape == 0x62) {
        buffer.write('\b');
        i++;
      } else if (escape == 0x74) {
        buffer.write('\t');
        i++;
      } else if (escape == 0x6E) {
        buffer.write('\n');
        i++;
      } else if (escape == 0x66) {
        buffer.write('\f');
        i++;
      } else if (escape == 0x72) {
        buffer.write('\r');
        i++;
      } else if (escape == 0x22) {
        buffer.write('"');
        i++;
      } else if (escape == 0x5C) {
        buffer.write(r'\');
        i++;
      } else if (escape == 0x75 || escape == 0x55) {
        final length = escape == 0x75 ? 4 : 8;
        i = _readUnicodeEscape(runes, i + 1, length, buffer);
      } else {
        throw const _TomlParseException();
      }
      continue;
    }
    if (rune < 0x20 || rune == 0x7F) throw const _TomlParseException();
    buffer.writeCharCode(rune);
    i++;
  }
  throw const _TomlParseException();
}

int _readUnicodeEscape(
  List<int> runes,
  int start,
  int length,
  StringBuffer buffer,
) {
  if (start + length > runes.length) throw const _TomlParseException();
  final hex = String.fromCharCodes(runes.sublist(start, start + length));
  if (!RegExp(r'^[0-9A-Fa-f]+$').hasMatch(hex)) {
    throw const _TomlParseException();
  }
  final code = int.parse(hex, radix: 16);
  if (code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF)) {
    throw const _TomlParseException();
  }
  buffer.writeCharCode(code);
  return start + length;
}

String _parseLiteralString(String raw) {
  final runes = raw.runes.toList();
  if (runes.length < 2 || runes.first != 0x27 || runes.last != 0x27) {
    throw const _TomlParseException();
  }
  for (var i = 1; i < runes.length - 1; i++) {
    final rune = runes[i];
    if (rune == 0x27 || rune < 0x20 || rune == 0x7F) {
      throw const _TomlParseException();
    }
  }
  return String.fromCharCodes(runes.sublist(1, runes.length - 1));
}

String _stripInlineComment(String input) {
  String? quote;
  var escaped = false;
  for (var i = 0; i < input.length; i++) {
    final char = input[i];
    if (quote != null) {
      if (quote == '"' && escaped) {
        escaped = false;
        continue;
      }
      if (quote == '"' && char == r'\') {
        escaped = true;
        continue;
      }
      if (char == quote) quote = null;
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
    } else if (char == '#') {
      return input.substring(0, i);
    }
  }
  return input;
}

bool _isSafeDirectoryEntry(String name) {
  if (name.startsWith('/') || name.startsWith('\\')) return false;
  if (name.contains('\\') || name.contains('\x00')) return false;
  if (RegExp(r'^[A-Za-z]:').hasMatch(name)) return false;
  for (final rune in name.runes) {
    if (rune < 0x20 || rune == 0x7F) return false;
  }
  final segments = name.substring(0, name.length - 1).split('/');
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.' || segment == '..') return false;
  }
  return true;
}

bool _isSafeRootFileName(String name) {
  if (name.isEmpty || name == '.' || name == '..') return false;
  if (name.contains('/') || name.contains('\\') || name.contains('\x00')) {
    return false;
  }
  if (RegExp(r'^[A-Za-z]:').hasMatch(name)) return false;
  for (final rune in name.runes) {
    if (rune < 0x20 || rune == 0x7F) return false;
  }
  return true;
}

String _extensionOf(String path) {
  final base = path.split(RegExp(r'[/\\]')).last;
  final dotIndex = base.lastIndexOf('.');
  if (dotIndex <= 0) return '';
  return base.substring(dotIndex + 1).toLowerCase();
}

String _coverExtension(String? coverFileName) {
  if (coverFileName == null) return 'jpg';
  final extension = _extensionOf(coverFileName);
  if (extension.isEmpty || !RegExp(r'^[a-z0-9]+$').hasMatch(extension)) {
    return 'jpg';
  }
  return extension;
}
