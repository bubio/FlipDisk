import 'emulator.dart';
import 'game.dart';

/// ゲーム一覧・Cover Flow の並び順キー（仕様書 §4.4）。
enum GameSortKey { title, releaseYear, publisher, genre, emulator, lastPlayed }

/// ヘッダを初めてクリックしたときの向き。日時だけは新しい順が自然なので降順。
bool defaultSortAscending(GameSortKey key) => key != GameSortKey.lastPlayed;

/// `library.json` の内容全体。棚の選択状態・並び順・効果音設定も含む
/// （前回選択の復元と設定画面の実装に必要な最小限。仕様書 §4.4 / §9）。
class LibraryData {
  LibraryData({
    List<Emulator>? emulators,
    List<Game>? games,
    this.selectedGameId,
    this.sortKey = GameSortKey.lastPlayed,
    this.sortAscending = false,
    this.soundEnabled = true,
  }) : emulators = emulators ?? [],
       games = games ?? [];

  List<Emulator> emulators;
  List<Game> games;
  String? selectedGameId;
  GameSortKey sortKey;
  bool sortAscending;
  bool soundEnabled;

  factory LibraryData.fromJson(Map<String, dynamic> json) {
    final sort = _readSort(json);
    return LibraryData(
      emulators: (json['emulators'] as List<dynamic>? ?? [])
          .map((e) => Emulator.fromJson(e as Map<String, dynamic>))
          .toList(),
      games: (json['games'] as List<dynamic>? ?? [])
          .map((e) => Game.fromJson(e as Map<String, dynamic>))
          .toList(),
      selectedGameId: json['selectedGameId'] as String?,
      sortKey: sort.key,
      sortAscending: sort.ascending,
      soundEnabled: json['soundEnabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'emulators': emulators.map((e) => e.toJson()).toList(),
      'games': games.map((g) => g.toJson()).toList(),
      'selectedGameId': selectedGameId,
      'sortKey': sortKey.name,
      'sortAscending': sortAscending,
      'soundEnabled': soundEnabled,
    };
  }
}

/// 並び順を読む。v3.3 までの `sortOrder`（recentlyPlayed / title）も受け付ける。
({GameSortKey key, bool ascending}) _readSort(Map<String, dynamic> json) {
  final keyName = json['sortKey'] as String?;
  final index = GameSortKey.values.indexWhere((key) => key.name == keyName);
  if (index != -1) {
    final key = GameSortKey.values[index];
    final ascending = json['sortAscending'] as bool?;
    return (key: key, ascending: ascending ?? defaultSortAscending(key));
  }
  if (json['sortOrder'] == 'title') {
    return (key: GameSortKey.title, ascending: true);
  }
  return (key: GameSortKey.lastPlayed, ascending: false);
}
