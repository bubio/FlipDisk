import '../models/game.dart';
import '../models/library_data.dart';

const _katakanaStart = 0x30A1;
const _katakanaEnd = 0x30F6;
const _katakanaToHiraganaOffset = 0x60;

/// 小文字化 + カタカナ→ひらがな変換による正規化（仕様書 §4.3）。
String normalize(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    if (rune >= _katakanaStart && rune <= _katakanaEnd) {
      buffer.writeCharCode(rune - _katakanaToHiraganaOffset);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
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
