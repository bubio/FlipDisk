import 'emulator.dart';
import 'game.dart';

/// 棚の並び順（仕様書 §4.4）。
enum SortOrder { recentlyPlayed, title }

/// `library.json` の内容全体。棚の選択状態・並び順・効果音設定も含む
/// （前回選択の復元と設定画面の実装に必要な最小限。仕様書 §4.4 / §9）。
class LibraryData {
  LibraryData({
    List<Emulator>? emulators,
    List<Game>? games,
    this.selectedGameId,
    this.sortOrder = SortOrder.recentlyPlayed,
    this.soundEnabled = true,
  }) : emulators = emulators ?? [],
       games = games ?? [];

  List<Emulator> emulators;
  List<Game> games;
  String? selectedGameId;
  SortOrder sortOrder;
  bool soundEnabled;

  factory LibraryData.fromJson(Map<String, dynamic> json) {
    return LibraryData(
      emulators: (json['emulators'] as List<dynamic>? ?? [])
          .map((e) => Emulator.fromJson(e as Map<String, dynamic>))
          .toList(),
      games: (json['games'] as List<dynamic>? ?? [])
          .map((e) => Game.fromJson(e as Map<String, dynamic>))
          .toList(),
      selectedGameId: json['selectedGameId'] as String?,
      sortOrder: SortOrder.values.firstWhere(
        (order) => order.name == json['sortOrder'],
        orElse: () => SortOrder.recentlyPlayed,
      ),
      soundEnabled: json['soundEnabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'emulators': emulators.map((e) => e.toJson()).toList(),
      'games': games.map((g) => g.toJson()).toList(),
      'selectedGameId': selectedGameId,
      'sortOrder': sortOrder.name,
      'soundEnabled': soundEnabled,
    };
  }
}
