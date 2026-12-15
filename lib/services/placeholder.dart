import 'dart:io';

import '../i18n/app_strings.dart';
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

/// 1 トークン分の展開結果。[value] は展開後の文字列、[hasEmpty] はトークン内の
/// いずれかのプレースホルダーが空文字列に展開されたかどうか（空値トークン省略の
/// 判定に使う。仕様書 §7.3）。
typedef _TokenExpander = Future<({String value, bool hasEmpty})> Function(
  String token, {
  String Function(String)? encode,
});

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
  final expand = _makeTokenExpander(game, paths, paramDefs);

  final result = <String>[];
  for (final token in tokens) {
    final expanded = await expand(token);
    if (!expanded.hasEmpty) result.add(expanded.value);
  }
  return result;
}

/// URL スキーム起動用に `template`（例:
/// `bubilator88://boot?disk0={rom}&system={system}`）を展開して 1 本の URL
/// 文字列を組み立てる（仕様書 §7.4 / §8.2）。CLI の `expandArguments` とは
/// 別経路にする理由は、クエリ値を確実に `Uri.encodeComponent`（RFC 3986,
/// 空白は `%20`）でエンコードする必要があるため — 日本語・スペース混じりの
/// パス（PC-88 ゲームでは常態）を、受け側が `+` を空白に戻さない実装
/// （Bubilator88 の `URLComponents` 等）でも壊れないように送る。
///
/// 展開規則:
/// - `?` より前（scheme://host/path）はエンコードせずそのまま展開する
///   （`/` や `:` を保持するため）。ここのプレースホルダーは通常無い。
/// - `?` より後ろは `&` でクエリ要素に分割し、各要素内の
///   プレースホルダー値だけを `Uri.encodeComponent` でエンコードする
///   （`disk0=` などのリテラルはそのまま通る）。
/// - クエリ要素内のいずれかのプレースホルダーが空に展開された場合、
///   その要素ごと省略する（空値トークン省略。仕様書 §7.3 をクエリ単位に適用。
///   例: `disk1={disk1}` は disk1 が空なら drive 1 未使用として丸ごと消える）。
/// - 未知のプレースホルダーは `UnknownPlaceholderException` を投げる。
Future<String> buildLaunchUrl({
  required String template,
  required Game game,
  required AppPaths paths,
  List<ParamDef> paramDefs = const [],
}) async {
  final expand = _makeTokenExpander(game, paths, paramDefs);

  final queryIndex = template.indexOf('?');
  final prefixTemplate = queryIndex < 0
      ? template
      : template.substring(0, queryIndex);
  final queryTemplate = queryIndex < 0
      ? ''
      : template.substring(queryIndex + 1);

  final prefix = (await expand(prefixTemplate)).value;

  final parts = <String>[];
  if (queryTemplate.isNotEmpty) {
    for (final part in queryTemplate.split('&')) {
      if (part.isEmpty) continue;
      final expanded = await expand(part, encode: Uri.encodeComponent);
      if (!expanded.hasEmpty) parts.add(expanded.value);
    }
  }

  return parts.isEmpty ? prefix : '$prefix?${parts.join('&')}';
}

/// [game] / [paths] / [paramDefs] を束縛したトークン展開クロージャを作る。
/// `{save_dir}` は初回参照時に 1 度だけ作成する（複数トークンで共有）。
_TokenExpander _makeTokenExpander(
  Game game,
  AppPaths paths,
  List<ParamDef> paramDefs,
) {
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

  return (token, {encode}) => _expandToken(
    token,
    rom: rom,
    romDir: romDir,
    romName: romName,
    resolveSaveDir: resolveSaveDir,
    paramDefs: paramDefs,
    params: game.params,
    encode: encode,
  );
}

/// 1 トークン内のプレースホルダーを展開する。[encode] が渡された場合は
/// **プレースホルダーの展開値のみ**を [encode] に通す（リテラル部分は素通し）
/// — URL クエリ値のエンコードに使う。
Future<({String value, bool hasEmpty})> _expandToken(
  String token, {
  required String rom,
  required String romDir,
  required String romName,
  required Future<String> Function() resolveSaveDir,
  required List<ParamDef> paramDefs,
  required Map<String, String> params,
  String Function(String)? encode,
}) async {
  final enc = encode ?? (String s) => s;
  final buffer = StringBuffer();
  var lastEnd = 0;
  var hasEmpty = false;
  for (final match in _placeholderPattern.allMatches(token)) {
    buffer.write(token.substring(lastEnd, match.start));
    final placeholder = match.group(0)!;
    final key = placeholder.substring(1, placeholder.length - 1);
    String value;
    switch (key) {
      case 'rom':
        value = rom;
        break;
      case 'rom_dir':
        value = romDir;
        break;
      case 'rom_name':
        value = romName;
        break;
      case 'working_dir':
        value = romDir;
        break;
      case 'save_dir':
        value = await resolveSaveDir();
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
        value = params[key] ?? paramDef.defaultValue;
    }
    if (value.isEmpty) hasEmpty = true;
    buffer.write(enc(value));
    lastEnd = match.end;
  }
  buffer.write(token.substring(lastEnd));
  return (value: buffer.toString(), hasEmpty: hasEmpty);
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
/// 違反があればエラーメッセージのリストを返す。問題なければ空リスト。
List<String> validateParamDefs(
  List<ParamDef> paramDefs, {
  AppStrings strings = const AppStrings(AppLanguage.ja),
}) {
  final errors = <String>[];
  final seenKeys = <String>{};
  for (final def in paramDefs) {
    if (!_validParamKeyPattern.hasMatch(def.key)) {
      errors.add(strings.validationKeyInvalid(def.key));
    }
    if (_reservedParamKeys.contains(def.key)) {
      errors.add(strings.validationKeyReserved(def.key));
    }
    if (!seenKeys.add(def.key)) {
      errors.add(strings.validationKeyDuplicate(def.key));
    }
    if (def.type == ParamType.choice) {
      if (def.choices.isEmpty) {
        errors.add(strings.validationChoiceRequired(def.key));
      } else if (!def.choices.contains(def.defaultValue)) {
        errors.add(strings.validationDefaultNotInChoices(def.key));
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
