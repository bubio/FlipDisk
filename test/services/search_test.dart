import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
import 'package:flipdisk/services/search.dart';
import 'package:flutter_test/flutter_test.dart';

Game _game(String id, String title, {DateTime? lastPlayedAt}) {
  return Game(
    id: id,
    title: title,
    romPath: '/roms/$id',
    emulatorId: 'e1',
    lastPlayedAt: lastPlayedAt,
  );
}

void main() {
  group('matchesQuery', () {
    test('大小文字を無視した部分一致', () {
      expect(matchesQuery('Ys III', 'ys'), isTrue);
      expect(matchesQuery('Ys III', 'III'), isTrue);
      expect(matchesQuery('Ys III', 'xanadu'), isFalse);
    });

    test('カタカナのクエリでひらがなタイトルにヒットする', () {
      expect(matchesQuery('ざなどぅ', 'ザナドゥ'), isTrue);
    });

    test('ひらがなのクエリでカタカナタイトルにヒットする', () {
      expect(matchesQuery('ザナドゥ', 'ざなどぅ'), isTrue);
    });

    test('空クエリは常にヒットする', () {
      expect(matchesQuery('Ys', ''), isTrue);
    });
  });

  group('compareGamesForSort', () {
    test('タイトル順は正規化タイトルの昇順', () {
      final a = _game('a', 'ざなどぅ');
      final b = _game('b', 'Ys');
      final games = [a, b]
        ..sort((x, y) => compareGamesForSort(x, y, SortOrder.title));
      expect(games.map((g) => g.id), ['b', 'a']);
    });

    test('最近遊んだ順は lastPlayedAt 降順', () {
      final older = _game('older', 'Older', lastPlayedAt: DateTime(2026, 1, 1));
      final newer = _game('newer', 'Newer', lastPlayedAt: DateTime(2026, 6, 1));
      final games = [older, newer]
        ..sort((x, y) => compareGamesForSort(x, y, SortOrder.recentlyPlayed));
      expect(games.map((g) => g.id), ['newer', 'older']);
    });

    test('未プレイ（null）はタイトル順で末尾に並ぶ', () {
      final played = _game(
        'played',
        'Zeta',
        lastPlayedAt: DateTime(2026, 1, 1),
      );
      final unplayedA = _game('unplayedA', 'Beta');
      final unplayedB = _game('unplayedB', 'Alpha');
      final games = [played, unplayedA, unplayedB]
        ..sort((x, y) => compareGamesForSort(x, y, SortOrder.recentlyPlayed));
      expect(games.map((g) => g.id), ['played', 'unplayedB', 'unplayedA']);
    });
  });
}
