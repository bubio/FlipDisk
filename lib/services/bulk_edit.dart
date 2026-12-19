import '../models/emulator.dart';
import '../models/game.dart';
import '../models/param_def.dart';
import 'd88.dart';

/// 複数ゲームへの一括編集の指定。各フィールドは null＝変更しない。
/// 値を持つレコードは「その値で上書き」で、`(value: null)` は「空にする」。
/// タイトル・ROM パス・カバー画像・概要・bank 型パラメータはゲームごとに
/// 固有なので対象外。
class GameBulkEdit {
  const GameBulkEdit({
    this.emulatorId,
    this.publisher,
    this.genre,
    this.releaseYear,
    this.releaseMonth,
    this.params = const {},
  });

  final String? emulatorId;
  final ({String? value})? publisher;
  final ({String? value})? genre;
  final ({int? value})? releaseYear;
  final ({int? value})? releaseMonth;

  /// choice / text 型パラメータの上書き値（key → 値）。
  final Map<String, String> params;

  bool get isEmpty =>
      emulatorId == null &&
      publisher == null &&
      genre == null &&
      releaseYear == null &&
      releaseMonth == null &&
      params.isEmpty;
}

/// [game] へ [edit] を適用する（保存はしない）。[emulator] は適用後の
/// エミュレータ。エミュレータを変えるときは、新しい paramDefs のうち
/// 未設定のキーを補う（choice / text は既定値、bank は D88 解析結果。
/// 既に値があるキーは上書きしない。単体編集と同じ扱い）。
Future<void> applyBulkEdit(
  Game game,
  GameBulkEdit edit,
  Emulator? emulator,
) async {
  if (edit.publisher case final v?) game.publisher = v.value;
  if (edit.genre case final v?) game.genre = v.value;
  if (edit.releaseYear case final v?) game.releaseYear = v.value;
  if (edit.releaseMonth case final v?) game.releaseMonth = v.value;

  final newEmulatorId = edit.emulatorId;
  if (newEmulatorId != null &&
      newEmulatorId != game.emulatorId &&
      emulator != null) {
    game.emulatorId = newEmulatorId;
    await _fillMissingParams(game, emulator);
  }
  game.params.addAll(edit.params);
}

Future<void> _fillMissingParams(Game game, Emulator emulator) async {
  List<D88Bank>? banks;
  var banksLoaded = false;
  var bankIndex = 0;
  for (final def in emulator.paramDefs) {
    if (def.type == ParamType.bank) {
      final index = bankIndex++;
      if (game.params.containsKey(def.key)) continue;
      if (!banksLoaded) {
        banksLoaded = true;
        if (game.romPath.toLowerCase().endsWith('.d88')) {
          banks = await readD88Banks(game.romPath);
        }
      }
      game.params[def.key] = (banks != null && index < banks.length)
          ? banks[index].number.toString()
          : '';
    } else {
      game.params.putIfAbsent(def.key, () => def.defaultValue);
    }
  }
}
