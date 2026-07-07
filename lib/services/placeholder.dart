import 'dart:io';

import '../models/game.dart';
import '../models/param_def.dart';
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
/// トークン内のいずれかのプレースホルダーが空文字列に展開された場合、
/// そのトークン全体を結果リストから除外する（仕様書 §7.3）。
Future<List<String>> expandArguments({
  required String arguments,
  required Game game,
  required AppPaths paths,
  List<ParamDef> paramDefs = const [],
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
    final expanded = await _expandToken(
      token,
      rom: rom,
      romDir: romDir,
      romName: romName,
      resolveSaveDir: resolveSaveDir,
      paramDefs: paramDefs,
      params: game.params,
    );
    if (expanded != null) result.add(expanded);
  }
  return result;
}

Future<String?> _expandToken(
  String token, {
  required String rom,
  required String romDir,
  required String romName,
  required Future<String> Function() resolveSaveDir,
  required List<ParamDef> paramDefs,
  required Map<String, String> params,
}) async {
  final buffer = StringBuffer();
  var lastEnd = 0;
  var hasEmptyPlaceholder = false;
  for (final match in _placeholderPattern.allMatches(token)) {
    buffer.write(token.substring(lastEnd, match.start));
    final placeholder = match.group(0)!;
    final key = placeholder.substring(1, placeholder.length - 1);
    switch (key) {
      case 'rom':
        buffer.write(rom);
        break;
      case 'rom_dir':
        buffer.write(romDir);
        break;
      case 'rom_name':
        buffer.write(romName);
        break;
      case 'working_dir':
        buffer.write(romDir);
        break;
      case 'save_dir':
        buffer.write(await resolveSaveDir());
        break;
      default:
        ParamDef? paramDef;
        for (final def in paramDefs) {
          if (def.key == key) {
            paramDef = def;
            break;
          }
        }
        if (paramDef == null) {
          throw UnknownPlaceholderException(placeholder);
        }
        final value = params[key] ?? paramDef.defaultValue;
        if (value.isEmpty) hasEmptyPlaceholder = true;
        buffer.write(value);
    }
    lastEnd = match.end;
  }
  buffer.write(token.substring(lastEnd));
  return hasEmptyPlaceholder ? null : buffer.toString();
}

const _reservedParamKeys = {
  'rom',
  'rom_dir',
  'rom_name',
  'save_dir',
  'working_dir',
};

final RegExp _validParamKeyPattern = RegExp(r'^[a-zA-Z0-9_]+$');

/// Emulator の `paramDefs` を保存する前に検証する純関数（仕様書 §6.3 / §7.2）。
/// 違反があればエラーメッセージ（日本語）のリストを返す。問題なければ空リスト。
List<String> validateParamDefs(List<ParamDef> paramDefs) {
  final errors = <String>[];
  final seenKeys = <String>{};
  for (final def in paramDefs) {
    if (!_validParamKeyPattern.hasMatch(def.key)) {
      errors.add('キー「${def.key}」は英数字と _ のみ使用できます');
    }
    if (_reservedParamKeys.contains(def.key)) {
      errors.add('キー「${def.key}」は予約語のため使用できません');
    }
    if (!seenKeys.add(def.key)) {
      errors.add('キー「${def.key}」が重複しています');
    }
    if (def.type == ParamType.choice) {
      if (def.choices.isEmpty) {
        errors.add('キー「${def.key}」は choice 型のため選択肢が 1 つ以上必要です');
      } else if (!def.choices.contains(def.defaultValue)) {
        errors.add('キー「${def.key}」の既定値は選択肢のいずれかである必要があります');
      }
    }
  }
  return errors;
}

String _basenameWithoutExtension(String path) {
  final base = path.replaceAll('\\', '/').split('/').last;
  final dotIndex = base.lastIndexOf('.');
  if (dotIndex <= 0) return base;
  return base.substring(0, dotIndex);
}
