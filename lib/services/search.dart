import '../models/game.dart';
import '../models/library_data.dart';

const _katakanaStart = 0x30A1;
const _katakanaEnd = 0x30F6;
const _katakanaToHiraganaOffset = 0x60;
const _combiningDakuten = 0x3099;
const _combiningHandakuten = 0x309A;

/// 半角カタカナ U+FF66〜U+FF9D に対応する全角カタカナ。
const _halfwidthKatakana =
    'ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノ'
    'ハヒフヘホマミムメモヤユヨラリルレロワン';

/// 濁点を付けると +1 になるひらがな（う→ゔ は別扱い）。
const _voicable = 'かきくけこさしすせそたちつてとはひふへほ';

/// 半濁点を付けると +2 になるひらがな。
const _semiVoicable = 'はひふへほ';

/// 検索・並び替え用の正規化（仕様書 §4.3）。
///
/// - 小文字化
/// - 全角英数記号→半角、全角スペース→半角
/// - 半角カタカナ→全角カタカナ（ﾀﾞ のような濁点付きも）
/// - カタカナ→ひらがな
/// - 濁点・半濁点が分離している文字（NFD。macOS のファイル名に多い
///   `カ` + U+3099）を合成済みの文字（`ガ`）へそろえる
String normalize(String input) {
  // 1 段目: 文字幅の統一と、半角カタカナの濁点を結合文字へ展開する。
  final expanded = <int>[];
  for (final rune in input.runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      expanded.add(rune - 0xFEE0);
    } else if (rune == 0x3000) {
      expanded.add(0x20);
    } else if (rune >= 0xFF66 && rune <= 0xFF9D) {
      expanded.add(_halfwidthKatakana.codeUnitAt(rune - 0xFF66));
    } else if (rune == 0xFF9E) {
      expanded.add(_combiningDakuten);
    } else if (rune == 0xFF9F) {
      expanded.add(_combiningHandakuten);
    } else {
      expanded.add(rune);
    }
  }
  // 2 段目: 小文字化し、カタカナをひらがなへ。結合濁点は直前の文字へ合成する。
  final out = <int>[];
  for (final rune in String.fromCharCodes(expanded).toLowerCase().runes) {
    if ((rune == _combiningDakuten || rune == _combiningHandakuten) &&
        out.isNotEmpty) {
      final composed = _compose(out.last, rune);
      if (composed != null) {
        out[out.length - 1] = composed;
        continue;
      }
    }
    if (rune >= _katakanaStart && rune <= _katakanaEnd) {
      out.add(rune - _katakanaToHiraganaOffset);
    } else {
      out.add(rune);
    }
  }
  return String.fromCharCodes(out);
}

/// ひらがな [base] に結合濁点 / 半濁点 [mark] を付けた合成済み文字
/// （合成できなければ null）。
int? _compose(int base, int mark) {
  final char = String.fromCharCode(base);
  if (mark == _combiningDakuten) {
    if (_voicable.contains(char)) return base + 1;
    if (char == 'う') return 0x3094; // ゔ
  } else if (_semiVoicable.contains(char)) {
    return base + 2;
  }
  return null;
}

/// 正規化した [title] が正規化した [query] を部分一致で含むか。
bool matchesQuery(String title, String query) {
  if (query.isEmpty) return true;
  return normalize(title).contains(normalize(query));
}

/// 一覧の並び順比較（仕様書 §4.4）。
/// [key] の列で [ascending] の向きに並べる。値が無い（null / 空文字）行は
/// 向きに関係なく末尾へ置き、同値なら正規化タイトルの昇順で安定させる。
/// [emulatorName] はエミュレータ列の比較に使う（id → 表示名）。
int compareGamesForSort(
  Game a,
  Game b,
  GameSortKey key, {
  bool ascending = true,
  String Function(String emulatorId)? emulatorName,
}) {
  final aMissing = _isMissing(a, key, emulatorName);
  final bMissing = _isMissing(b, key, emulatorName);
  if (aMissing != bMissing) return aMissing ? 1 : -1;
  if (!aMissing) {
    final result = _comparePresent(a, b, key, emulatorName);
    if (result != 0) return ascending ? result : -result;
  }
  return normalize(a.title).compareTo(normalize(b.title));
}

bool _isMissing(
  Game game,
  GameSortKey key,
  String Function(String emulatorId)? emulatorName,
) {
  switch (key) {
    case GameSortKey.title:
      return false;
    case GameSortKey.releaseYear:
      return game.releaseYear == null;
    case GameSortKey.publisher:
      return _isBlank(game.publisher);
    case GameSortKey.genre:
      return _isBlank(game.genre);
    case GameSortKey.emulator:
      return _isBlank(emulatorName?.call(game.emulatorId));
    case GameSortKey.lastPlayed:
      return game.lastPlayedAt == null;
  }
}

int _comparePresent(
  Game a,
  Game b,
  GameSortKey key,
  String Function(String emulatorId)? emulatorName,
) {
  switch (key) {
    case GameSortKey.title:
      return normalize(a.title).compareTo(normalize(b.title));
    case GameSortKey.releaseYear:
      final byYear = a.releaseYear!.compareTo(b.releaseYear!);
      if (byYear != 0) return byYear;
      return (a.releaseMonth ?? 0).compareTo(b.releaseMonth ?? 0);
    case GameSortKey.publisher:
      return _compareText(a.publisher!, b.publisher!);
    case GameSortKey.genre:
      return _compareText(a.genre!, b.genre!);
    case GameSortKey.emulator:
      return _compareText(
        emulatorName!.call(a.emulatorId),
        emulatorName.call(b.emulatorId),
      );
    case GameSortKey.lastPlayed:
      return a.lastPlayedAt!.compareTo(b.lastPlayedAt!);
  }
}

bool _isBlank(String? value) => value == null || value.trim().isEmpty;

int _compareText(String a, String b) =>
    normalize(a.trim()).compareTo(normalize(b.trim()));
