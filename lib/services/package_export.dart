import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/emulator.dart';
import '../models/game.dart';
import '../models/param_def.dart';
import 'd88.dart';
import 'zip_writer.dart';

/// ゲームパッケージのエクスポートに失敗した理由。
enum PackageExportFailureReason {
  romNotFound,
  invalidD88,
  emptyPlaylist,
  playlistEntryUnsupported,
  outputWriteFailed,
}

/// エクスポート失敗。UI 側で理由とパスを表示する。
class PackageExportException implements Exception {
  const PackageExportException(this.reason, [this.path]);

  final PackageExportFailureReason reason;
  final String? path;

  @override
  String toString() => 'PackageExportException(${reason.name}, $path)';
}

/// 1 ゲームを `<outputDirectory>/<title>.zip` へ書き出す。
/// 同じ名前のファイルがあれば ` (2)` のように連番を付けて上書きしない。
Future<String> exportGamePackage({
  required Game game,
  required Emulator? emulator,
  required Directory coversDir,
  required String outputDirectory,
  DateTime? timestamp,
}) async {
  final romEntry = await _loadRomEntry(game.romPath);
  final cover = await _loadCover(coversDir, game.coverImage);
  final toml = buildMetaToml(
    game: game,
    emulator: emulator,
    coverFileName: cover?.fileName,
  );
  final entries = <ZipEntryData>[
    ZipEntryData(
      name: 'meta.toml',
      bytes: Uint8List.fromList(utf8.encode(toml)),
    ),
    if (cover != null) ZipEntryData(name: cover.fileName, bytes: cover.bytes),
    ZipEntryData(name: romEntry.fileName, bytes: romEntry.bytes),
  ];
  final zipBytes = buildZip(entries, timestamp: timestamp);

  final directory = Directory(outputDirectory);
  if (!await directory.exists()) {
    throw PackageExportException(
      PackageExportFailureReason.outputWriteFailed,
      outputDirectory,
    );
  }
  final outputPath = await _uniqueOutputPath(directory, game.title);
  final tmpFile = File('$outputPath.tmp');
  try {
    await tmpFile.writeAsBytes(zipBytes, flush: true);
    await tmpFile.rename(outputPath);
    return outputPath;
  } on FileSystemException {
    if (await tmpFile.exists()) {
      try {
        await tmpFile.delete();
      } on FileSystemException {
        // 一時ファイルの削除失敗で元のエラーを隠さない。
      }
    }
    throw PackageExportException(
      PackageExportFailureReason.outputWriteFailed,
      outputPath,
    );
  }
}

/// `meta.toml` の内容を生成する。未設定の任意項目は出力しない。
String buildMetaToml({
  required Game game,
  Emulator? emulator,
  String? coverFileName,
}) {
  final lines = <String>[
    'schemaVersion = 1',
    'title = ${_tomlString(game.title)}',
  ];
  final maker = game.publisher;
  if (maker != null && maker.isNotEmpty) {
    lines.add('maker = ${_tomlString(maker)}');
  }
  final releaseYear = game.releaseYear;
  if (releaseYear != null) {
    lines.add('releaseYear = $releaseYear');
  }
  final releaseMonth = game.releaseMonth;
  if (releaseMonth != null) {
    lines.add('releaseMonth = $releaseMonth');
  }
  final genre = game.genre;
  if (genre != null && genre.isNotEmpty) {
    lines.add('genre = ${_tomlString(genre)}');
  }
  final description = game.overview;
  if (description != null && description.isNotEmpty) {
    lines.add('description = ${_tomlString(description)}');
  }
  final lastPlayedAt = game.lastPlayedAt;
  if (lastPlayedAt != null) {
    lines.add(
      'lastPlayedAt = ${_tomlString(lastPlayedAt.toUtc().toIso8601String())}',
    );
  }
  if (coverFileName != null) {
    lines.add('cover = ${_tomlString(coverFileName)}');
  }

  final machine = _machineFor(game, emulator);
  if (machine.boot != null || machine.clock != null || machine.extram != null) {
    lines.add('');
    lines.add('[machine]');
    if (machine.boot != null) {
      lines.add('boot = ${_tomlString(machine.boot!)}');
    }
    if (machine.clock != null) {
      lines.add('clock = ${machine.clock}');
    }
    if (machine.extram != null) {
      lines.add('extram = ${machine.extram}');
    }
  }
  return '${lines.join('\n')}\n';
}

String _tomlString(String value) {
  final buffer = StringBuffer('"');
  for (final rune in value.runes) {
    switch (rune) {
      case 0x08:
        buffer.write(r'\b');
      case 0x09:
        buffer.write(r'\t');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0C:
        buffer.write(r'\f');
      case 0x0D:
        buffer.write(r'\r');
      case 0x22:
        buffer.write(r'\"');
      case 0x5C:
        buffer.write(r'\\');
      default:
        if (rune < 0x20 || rune == 0x7F) {
          buffer.write(
            '\\u${rune.toRadixString(16).padLeft(4, '0').toUpperCase()}',
          );
        } else {
          buffer.writeCharCode(rune);
        }
    }
  }
  buffer.write('"');
  return buffer.toString();
}

/// FlipDisk の汎用パラメータから、meta.toml の `[machine]` 相当を推定する。
/// 既知のキー（`system` / `boot` / `clock` / `extram`）に一致し、既知の値の
/// ときだけ出力する。分からない値は無視する。
({String? boot, int? clock, int? extram}) _machineFor(
  Game game,
  Emulator? emulator,
) {
  final effective = <String, String>{};
  for (final def in emulator?.paramDefs ?? const <ParamDef>[]) {
    effective[def.key] = game.params[def.key] ?? def.defaultValue;
  }
  for (final entry in game.params.entries) {
    effective.putIfAbsent(entry.key, () => entry.value);
  }

  String? boot;
  final bootValue = effective['boot']?.trim().toLowerCase();
  if (const {'n88-v2', 'n88-v1h', 'n88-v1s', 'n-basic'}.contains(bootValue)) {
    boot = bootValue;
  }
  boot ??= switch (effective['system']?.trim().toUpperCase()) {
    'V2' => 'n88-v2',
    'V1H' => 'n88-v1h',
    'V1S' => 'n88-v1s',
    'N' => 'n-basic',
    _ => null,
  };

  int? clock;
  final clockValue = effective['clock']?.trim();
  if (clockValue == '4') clock = 4;
  if (clockValue == '8') clock = 8;

  int? extram;
  final extramValue = effective['extram']?.trim();
  if (extramValue == '0') extram = 0;
  if (extramValue == '1') extram = 1;
  if (extramValue == '8') extram = 8;

  return (boot: boot, clock: clock, extram: extram);
}

Future<({String fileName, Uint8List bytes})> _loadRomEntry(
  String romPath,
) async {
  final extension = _extensionOf(romPath);
  final fileName = _baseNameOf(romPath);
  final file = File(romPath);
  if (!await file.exists()) {
    throw PackageExportException(
      PackageExportFailureReason.romNotFound,
      romPath,
    );
  }
  if (extension == 'd88') {
    if (await readD88Banks(romPath) == null) {
      throw PackageExportException(
        PackageExportFailureReason.invalidD88,
        romPath,
      );
    }
    return (fileName: fileName, bytes: await file.readAsBytes());
  }
  if (extension != 'm3u') {
    // D88 以外のゲームファイル（7z / zip など）はファイル名も内容も変えずに同梱する。
    return (fileName: fileName, bytes: await file.readAsBytes());
  }

  final text = utf8
      .decode(await file.readAsBytes(), allowMalformed: true)
      .replaceFirst('\uFEFF', '');
  final builder = BytesBuilder(copy: false);
  var count = 0;
  for (final rawLine in const LineSplitter().convert(text)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final entryPath = _resolvePlaylistPath(file.parent.path, line);
    if (_extensionOf(entryPath) != 'd88') {
      throw PackageExportException(
        PackageExportFailureReason.playlistEntryUnsupported,
        entryPath,
      );
    }
    final entryFile = File(entryPath);
    if (!await entryFile.exists()) {
      throw PackageExportException(
        PackageExportFailureReason.romNotFound,
        entryPath,
      );
    }
    if (await readD88Banks(entryPath) == null) {
      throw PackageExportException(
        PackageExportFailureReason.invalidD88,
        entryPath,
      );
    }
    builder.add(await entryFile.readAsBytes());
    count++;
  }
  if (count == 0) {
    throw PackageExportException(
      PackageExportFailureReason.emptyPlaylist,
      romPath,
    );
  }
  final dotIndex = fileName.lastIndexOf('.');
  final convertedName = dotIndex > 0
      ? '${fileName.substring(0, dotIndex)}.d88'
      : 'game.d88';
  return (fileName: convertedName, bytes: builder.takeBytes());
}

String _resolvePlaylistPath(String parentDir, String entry) {
  final normalized = entry.replaceAll(r'\', '/');
  if (normalized.startsWith('/') ||
      normalized.startsWith('//') ||
      RegExp(r'^[A-Za-z]:/').hasMatch(normalized)) {
    return normalized;
  }
  return '$parentDir/$normalized';
}

Future<({String fileName, Uint8List bytes})?> _loadCover(
  Directory coversDir,
  String? coverImage,
) async {
  if (coverImage == null || coverImage.isEmpty) return null;
  final file = File('${coversDir.path}/$coverImage');
  if (!await file.exists()) return null;
  var extension = _extensionOf(coverImage);
  if (extension.isEmpty || !RegExp(r'^[a-z0-9]+$').hasMatch(extension)) {
    extension = 'jpg';
  }
  return (fileName: 'cover.$extension', bytes: await file.readAsBytes());
}

String _baseNameOf(String path) => path.split(RegExp(r'[/\\]')).last;

String _extensionOf(String path) {
  final name = _baseNameOf(path);
  final dotIndex = name.lastIndexOf('.');
  if (dotIndex <= 0) return '';
  return name.substring(dotIndex + 1).toLowerCase();
}

Future<String> _uniqueOutputPath(Directory outputDir, String title) async {
  final base = _sanitizeFileName(title);
  var counter = 1;
  while (true) {
    final suffix = counter == 1 ? '' : ' ($counter)';
    final candidate = '${outputDir.path}/$base$suffix.zip';
    if (!await File(candidate).exists()) return candidate;
    counter++;
  }
}

String _sanitizeFileName(String title) {
  final replaced = title
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F\x7F]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '')
      .trim();
  final runes = replaced.runes.toList();
  final limited = runes.length > 80
      ? String.fromCharCodes(runes.take(80))
      : replaced;
  final result = limited.trim();
  return result.isEmpty ? 'game' : result;
}
