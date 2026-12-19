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

    test('濁点が分離した（NFD の）タイトルにも合成済みのクエリでヒットする', () {
      // macOS のファイル名由来: カ + U+3099 + ン + タ + U+3099 + ム
      const nfd = 'Z\u30AB\u3099\u30F3\u30BF\u3099\u30E0';
      expect(matchesQuery(nfd, 'ガンダム'), isTrue);
      expect(matchesQuery(nfd, 'がんだむ'), isTrue);
      expect(matchesQuery('ハ\u309Aンダ', 'パンダ'), isTrue);
      expect(matchesQuery('ウ\u3099ァルキリー', 'ヴァルキリー'), isTrue);
    });

    test('半角カタカナ・全角英数でもヒットする', () {
      expect(matchesQuery('ｶﾞﾝﾀﾞﾑ ﾀｸﾃｨｶﾙ', 'ガンダム'), isTrue);
      expect(matchesQuery('ガンダム', 'ｶﾞﾝﾀﾞﾑ'), isTrue);
      expect(matchesQuery('ＺガンダムＸ', 'zガンダムx'), isTrue);
      expect(matchesQuery('A　B', 'a b'), isTrue);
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
        ..sort((x, y) => compareGamesForSort(x, y, GameSortKey.title));
      expect(games.map((g) => g.id), ['b', 'a']);
    });

    test('同じ列で降順にできる', () {
      final a = _game('a', 'Alpha');
      final b = _game('b', 'Beta');
      final games = [a, b]
        ..sort(
          (x, y) =>
              compareGamesForSort(x, y, GameSortKey.title, ascending: false),
        );
      expect(games.map((g) => g.id), ['b', 'a']);
    });

    test('最終プレイは日時順、未プレイは向きに関係なく末尾', () {
      final older = _game('older', 'Older', lastPlayedAt: DateTime(2026, 1, 1));
      final newer = _game('newer', 'Newer', lastPlayedAt: DateTime(2026, 6, 1));
      final unplayed = _game('unplayed', 'Alpha');
      final games = [older, unplayed, newer]
        ..sort(
          (x, y) => compareGamesForSort(
            x,
            y,
            GameSortKey.lastPlayed,
            ascending: false,
          ),
        );
      expect(games.map((g) => g.id), ['newer', 'older', 'unplayed']);

      final ascending = [older, unplayed, newer]
        ..sort((x, y) => compareGamesForSort(x, y, GameSortKey.lastPlayed));
      expect(ascending.map((g) => g.id), ['older', 'newer', 'unplayed']);
    });

    test('発売年は年→月の順で比較する', () {
      final a = _game('a', 'A')..releaseYear = 1987;
      a.releaseMonth = 12;
      final b = _game('b', 'B')..releaseYear = 1987;
      b.releaseMonth = 6;
      final c = _game('c', 'C')..releaseYear = 1986;
      final games = [a, b, c]
        ..sort((x, y) => compareGamesForSort(x, y, GameSortKey.releaseYear));
      expect(games.map((g) => g.id), ['c', 'b', 'a']);
    });

    test('発売元・ジャンル・エミュレータは表示名の昇順', () {
      final a = _game('a', 'A')
        ..publisher = 'Konami'
        ..genre = 'ADV';
      final b = _game('b', 'B')
        ..publisher = 'Falcom'
        ..genre = 'RPG'
        ..emulatorId = 'e2';

      final byPublisher = [a, b]
        ..sort((x, y) => compareGamesForSort(x, y, GameSortKey.publisher));
      expect(byPublisher.map((g) => g.id), ['b', 'a']);

      final byGenre = [a, b]
        ..sort((x, y) => compareGamesForSort(x, y, GameSortKey.genre));
      expect(byGenre.map((g) => g.id), ['a', 'b']);

      final byEmulator = [a, b]
        ..sort(
          (x, y) => compareGamesForSort(
            x,
            y,
            GameSortKey.emulator,
            emulatorName: (id) => id == 'e1' ? 'XM8' : 'M88M',
          ),
        );
      expect(byEmulator.map((g) => g.id), ['b', 'a']);
    });
  });
}
