import '../i18n/app_language.dart';
import 'app_theme.dart';
import 'emulator.dart';
import 'game.dart';
import 'window_state.dart';

/// ゲーム一覧・Cover Flow の並び順キー（仕様書 §4.4）。
enum GameSortKey { title, releaseYear, publisher, genre, emulator, lastPlayed }

/// ヘッダを初めてクリックしたときの向き。日時だけは新しい順が自然なので降順。
bool defaultSortAscending(GameSortKey key) => key != GameSortKey.lastPlayed;

/// `library.json` の内容全体。棚の選択状態・並び順・効果音設定・ウィンドウと
/// スプリットの状態も含む（前回選択の復元と設定画面の実装に必要な最小限。
/// 仕様書 §4.4 / §9）。
class LibraryData {
  LibraryData({
    List<Emulator>? emulators,
    List<Game>? games,
    this.selectedGameId,
    this.sortKey = GameSortKey.lastPlayed,
    this.sortAscending = false,
    this.soundEnabled = true,
    this.language = AppLanguage.ja,
    this.themeMode = AppThemeMode.system,
    this.windowState,
    this.sourcePaneWidth = defaultSourcePaneWidth,
    this.listFraction = defaultListFraction,
  }) : emulators = emulators ?? [],
       games = games ?? [];

  /// ソース一覧の幅の初期値。最小幅も同じ値（仕様書 §5.1）。
  static const double defaultSourcePaneWidth = 180;

  /// ゲーム一覧が占める高さの割合の初期値（仕様書 §5.1）。
  static const double defaultListFraction = 0.45;

  List<Emulator> emulators;
  List<Game> games;
  String? selectedGameId;
  GameSortKey sortKey;
  bool sortAscending;
  bool soundEnabled;
  AppLanguage language;
  AppThemeMode themeMode;
  WindowState? windowState;
  double sourcePaneWidth;
  double listFraction;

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
      language: AppLanguage.values.firstWhere(
        (value) => value.name == json['language'],
        orElse: () => AppLanguage.ja,
      ),
      themeMode: AppThemeMode.values.firstWhere(
        (value) => value.name == json['themeMode'],
        orElse: () => AppThemeMode.system,
      ),
      windowState: WindowState.fromJson(json['window']),
      sourcePaneWidth: _readPositive(
        json['sourcePaneWidth'],
        defaultSourcePaneWidth,
      ),
      listFraction: _readFraction(json['listFraction'], defaultListFraction),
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
      'language': language.name,
      'themeMode': themeMode.name,
      'window': windowState?.toJson(),
      'sourcePaneWidth': sourcePaneWidth,
      'listFraction': listFraction,
    };
  }
}

/// 0 より大きい有限値だけを受け付け、それ以外は [fallback] にする。
double _readPositive(Object? value, double fallback) {
  if (value is! num) return fallback;
  final result = value.toDouble();
  return result.isFinite && result > 0 ? result : fallback;
}

/// 0〜1 の範囲の有限値だけを受け付け、それ以外は [fallback] にする。
double _readFraction(Object? value, double fallback) {
  if (value is! num) return fallback;
  final result = value.toDouble();
  return result.isFinite && result > 0 && result < 1 ? result : fallback;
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
