import 'dart:io';

import '../models/game.dart';
import 'app_paths.dart';

/// 未知のプレースホルダーが残っていた場合に投げる例外（仕様書 §7: 黙って無視しない）。
class UnknownPlaceholderException implements Exception {
  UnknownPlaceholderException(this.placeholder);

  final String placeholder;

  @override
  String toString() => 'Unknown placeholder: $placeholder';
}

final RegExp _placeholderPattern = RegExp(r'\{[^{}]*\}');

/// `Emulator.arguments` を空白区切りで引数リストへ分割してから各要素の
/// プレースホルダーを展開する（仕様書 §7）。展開後の値にスペースが含まれても
/// 1 引数のまま扱われる（シェルを経由しないため）。
Future<List<String>> expandArguments({
  required String arguments,
  required Game game,
  required AppPaths paths,
}) async {
  final tokens = arguments.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);

  final romFile = File(game.romPath).absolute;
  final rom = romFile.path;
  final romDir = romFile.parent.path;
  final romName = _basenameWithoutExtension(romFile.path);

  String? saveDir;
  Future<String> resolveSaveDir() async {
    if (saveDir != null) return saveDir!;
    final dir = Directory('${paths.savesDir.path}/${game.id}');
    await dir.create(recursive: true);
    saveDir = dir.absolute.path;
    return saveDir!;
  }

  final result = <String>[];
  for (final token in tokens) {
    result.add(
      await _expandToken(
        token,
        rom: rom,
        romDir: romDir,
        romName: romName,
        resolveSaveDir: resolveSaveDir,
      ),
    );
  }
  return result;
}

Future<String> _expandToken(
  String token, {
  required String rom,
  required String romDir,
  required String romName,
  required Future<String> Function() resolveSaveDir,
}) async {
  final buffer = StringBuffer();
  var lastEnd = 0;
  for (final match in _placeholderPattern.allMatches(token)) {
    buffer.write(token.substring(lastEnd, match.start));
    final placeholder = match.group(0)!;
    switch (placeholder) {
      case '{rom}':
        buffer.write(rom);
        break;
      case '{rom_dir}':
        buffer.write(romDir);
        break;
      case '{rom_name}':
        buffer.write(romName);
        break;
      case '{working_dir}':
        buffer.write(romDir);
        break;
      case '{save_dir}':
        buffer.write(await resolveSaveDir());
        break;
      default:
        throw UnknownPlaceholderException(placeholder);
    }
    lastEnd = match.end;
  }
  buffer.write(token.substring(lastEnd));
  return buffer.toString();
}

String _basenameWithoutExtension(String path) {
  final base = path.replaceAll('\\', '/').split('/').last;
  final dotIndex = base.lastIndexOf('.');
  if (dotIndex <= 0) return base;
  return base.substring(0, dotIndex);
}
