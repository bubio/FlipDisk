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

/// 棚の並び順比較（仕様書 §4.4）。
/// - [SortOrder.title]: 正規化タイトルの昇順。
/// - [SortOrder.recentlyPlayed]: lastPlayedAt 降順。null（未プレイ）はタイトル順で末尾。
int compareGamesForSort(Game a, Game b, SortOrder sortOrder) {
  if (sortOrder == SortOrder.title) {
    return normalize(a.title).compareTo(normalize(b.title));
  }
  final aPlayed = a.lastPlayedAt;
  final bPlayed = b.lastPlayedAt;
  if (aPlayed == null && bPlayed == null) {
    return normalize(a.title).compareTo(normalize(b.title));
  }
  if (aPlayed == null) return 1;
  if (bPlayed == null) return -1;
  return bPlayed.compareTo(aPlayed);
}
