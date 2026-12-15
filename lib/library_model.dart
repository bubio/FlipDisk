import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'i18n/app_strings.dart';
import 'models/app_theme.dart';
import 'models/emulator.dart';
import 'models/game.dart';
import 'models/library_data.dart';
import 'models/param_def.dart';
import 'models/window_state.dart';
import 'services/app_paths.dart';
import 'services/default_emulator.dart';
import 'services/launcher.dart' as launcher;
import 'services/library_store.dart';
import 'services/search.dart';

const _uuid = Uuid();

/// アプリ全体の状態を保持する ChangeNotifier。変更のたびに即時保存する
/// （仕様書 §6.3）。
class LibraryModel extends ChangeNotifier {
  LibraryModel._(this._paths, this._store, this._data);

  final AppPaths _paths;
  final LibraryStore _store;
  final LibraryData _data;

  static Future<LibraryModel> load() async {
    return loadFrom(
      await AppPaths.resolve(),
      seedEmulator: () => buildDefaultEmulator(defaultTargetPlatform),
    );
  }

  /// [paths] を指定して読み込む。テストから任意のディレクトリを指すために使う。
  ///
  /// [seedEmulator] を渡すと、`library.json` が無い初回起動時と破損時だけ
  /// そのエミュレータを登録して保存する（仕様書 §8.3）。一度保存された後に
  /// ユーザーが削除しても復活しない。
  static Future<LibraryModel> loadFrom(
    AppPaths paths, {
    Emulator? Function()? seedEmulator,
  }) async {
    final store = LibraryStore(paths);
    final result = await store.load();
    final data = result.data;
    if (seedEmulator != null && (result.isFirstRun || result.wasCorrupted)) {
      final emulator = seedEmulator();
      if (emulator != null) {
        data.emulators.insert(0, emulator);
        await store.save(data);
      }
    }
    return LibraryModel._(paths, store, data);
  }

  AppPaths get paths => _paths;
  List<Emulator> get emulators => List.unmodifiable(_data.emulators);
  String? get selectedGameId => _data.selectedGameId;
  GameSortKey get sortKey => _data.sortKey;
  bool get sortAscending => _data.sortAscending;
  bool get soundEnabled => _data.soundEnabled;
  AppLanguage get language => _data.language;
  AppThemeMode get themeMode => _data.themeMode;
  WindowState? get windowState => _data.windowState;
  double get sourcePaneWidth => _data.sourcePaneWidth;
  double get listFraction => _data.listFraction;

  /// 現在の並び順で並べたゲーム一覧（仕様書 §4.4）。
  List<Game> get games {
    final names = {for (final e in _data.emulators) e.id: e.name};
    final list = List<Game>.from(_data.games)
      ..sort(
        (a, b) => compareGamesForSort(
          a,
          b,
          _data.sortKey,
          ascending: _data.sortAscending,
          emulatorName: (id) => names[id] ?? '',
        ),
      );
    return List.unmodifiable(list);
  }

  /// 同じ列なら昇順・降順を反転し、別の列ならその列の既定方向で並べる。
  Future<void> toggleSort(GameSortKey key) async {
    final sameKey = _data.sortKey == key;
    await setSort(
      key,
      ascending: sameKey ? !_data.sortAscending : defaultSortAscending(key),
    );
  }

  Future<void> setSort(GameSortKey key, {required bool ascending}) async {
    if (_data.sortKey == key && _data.sortAscending == ascending) return;
    _data.sortKey = key;
    _data.sortAscending = ascending;
    await _persist();
  }

  Future<void> setSoundEnabled(bool enabled) async {
    if (_data.soundEnabled == enabled) return;
    _data.soundEnabled = enabled;
    await _persist();
  }

  /// 表示言語は UI 全体の文言に影響するため、保存を待たずに通知して
  /// 即座に切り替える（保存に失敗しても選択はこのセッション中有効）。
  Future<void> setLanguage(AppLanguage language) async {
    if (_data.language == language) return;
    _data.language = language;
    notifyListeners();
    await _store.save(_data);
  }

  /// 外観も即座に切り替えたいので、言語と同じく保存を待たずに通知する。
  Future<void> setThemeMode(AppThemeMode mode) async {
    if (_data.themeMode == mode) return;
    _data.themeMode = mode;
    notifyListeners();
    await _store.save(_data);
  }

  /// ウィンドウ状態は移動・リサイズ中に連続して届くため、ここではメモリ上だけ
  /// 更新する。保存は監視役（services/window_state.dart）が間引いて
  /// `persistNow` を呼ぶ。
  void updateWindowState(WindowState state) {
    if (_data.windowState == state) return;
    _data.windowState = state;
  }

  /// ソース一覧の幅。ドラッグ終了時に一度だけ呼ぶ（途中は UI 側の状態）。
  Future<void> setSourcePaneWidth(double width) async {
    if (_data.sourcePaneWidth == width) return;
    _data.sourcePaneWidth = width;
    await _store.save(_data);
  }

  /// Cover Flow とゲーム一覧の高さ比。ドラッグ終了時に一度だけ呼ぶ。
  Future<void> setListFraction(double fraction) async {
    if (_data.listFraction == fraction) return;
    _data.listFraction = fraction;
    await _store.save(_data);
  }

  Future<void> _persist() async {
    await _store.save(_data);
    notifyListeners();
  }

  Emulator? emulatorById(String id) {
    for (final emulator in _data.emulators) {
      if (emulator.id == id) return emulator;
    }
    return null;
  }

  Future<Emulator> addEmulator({
    required String name,
    required String executable,
    required String arguments,
    LaunchMode launchMode = LaunchMode.commandLine,
    List<ParamDef> paramDefs = const [],
  }) async {
    final emulator = Emulator(
      id: _uuid.v4(),
      name: name,
      executable: executable,
      arguments: arguments,
      launchMode: launchMode,
      paramDefs: paramDefs,
    );
    _data.emulators.add(emulator);
    await _persist();
    return emulator;
  }

  Future<void> updateEmulator(Emulator emulator) async {
    final index = _data.emulators.indexWhere((e) => e.id == emulator.id);
    if (index == -1) return;
    _data.emulators[index] = emulator;
    await _persist();
  }

  Future<void> deleteEmulator(String id) async {
    _data.emulators.removeWhere((e) => e.id == id);
    await _persist();
  }

  Future<Game> addGame({
    required String title,
    required String romPath,
    required String emulatorId,
    Map<String, String> params = const {},
    String? publisher,
    String? genre,
    int? releaseYear,
    int? releaseMonth,
    String? overview,
  }) async {
    final game = Game(
      id: _uuid.v4(),
      title: title,
      romPath: romPath,
      emulatorId: emulatorId,
      params: params,
      publisher: publisher,
      genre: genre,
      releaseYear: releaseYear,
      releaseMonth: releaseMonth,
      overview: overview,
    );
    _data.games.add(game);
    await _persist();
    return game;
  }

  /// フォルダ一括取込用の一括追加（仕様書 §4.1.2）。既登録の romPath（完全一致）は
  /// スキップする。追加が 1 件も無い場合を除き、`_persist()` は最後に 1 回だけ呼ぶ
  /// （→ 開発計画書 §2 注意点 12）。
  Future<({int added, int skipped})> addGames({
    required String emulatorId,
    required List<({String title, String romPath, Map<String, String> params})>
    entries,
  }) async {
    final existingPaths = _data.games.map((g) => g.romPath).toSet();
    var added = 0;
    var skipped = 0;
    for (final entry in entries) {
      if (!existingPaths.add(entry.romPath)) {
        skipped++;
        continue;
      }
      _data.games.add(
        Game(
          id: _uuid.v4(),
          title: entry.title,
          romPath: entry.romPath,
          emulatorId: emulatorId,
          params: entry.params,
        ),
      );
      added++;
    }
    if (added > 0) {
      await _persist();
    }
    return (added: added, skipped: skipped);
  }

  Future<void> updateGame(Game game) async {
    final index = _data.games.indexWhere((g) => g.id == game.id);
    if (index == -1) return;
    _data.games[index] = game;
    await _persist();
  }

  Future<void> deleteGame(String id) async {
    final index = _data.games.indexWhere((g) => g.id == id);
    if (index == -1) return;
    final game = _data.games[index];
    final coverImage = game.coverImage;
    if (coverImage != null) {
      final coverFile = File('${_paths.coversDir.path}/$coverImage');
      if (await coverFile.exists()) {
        await coverFile.delete();
      }
    }
    _data.games.removeAt(index);
    if (_data.selectedGameId == id) {
      _data.selectedGameId = null;
    }
    await _persist();
  }

  /// [sourceFilePath] を `covers/<game.id>.<ext>` へコピーし、ゲームへ紐付ける。
  Future<void> setCoverImage(String gameId, String sourceFilePath) async {
    final index = _data.games.indexWhere((g) => g.id == gameId);
    if (index == -1) return;
    final game = _data.games[index];

    final dotIndex = sourceFilePath.lastIndexOf('.');
    final extension = dotIndex == -1 ? '' : sourceFilePath.substring(dotIndex);
    final fileName = '${game.id}$extension';

    final oldCover = game.coverImage;
    final destFile = File('${_paths.coversDir.path}/$fileName');
    await File(sourceFilePath).copy(destFile.path);

    if (oldCover != null && oldCover != fileName) {
      final oldFile = File('${_paths.coversDir.path}/$oldCover');
      if (await oldFile.exists()) {
        await oldFile.delete();
      }
    }

    game.coverImage = fileName;
    await _persist();
  }

  /// 選択位置はメモリ上のみ更新し、保存はアプリ終了時にまとめて行う
  /// （キー連打のたびに library.json 全体を書き直さないため）。
  Future<void> setSelectedGameId(String? id) async {
    if (_data.selectedGameId == id) return;
    _data.selectedGameId = id;
    notifyListeners();
  }

  /// 現在の状態を即時保存する。アプリ終了時に選択位置を残すために使う。
  Future<void> persistNow() => _store.save(_data);

  Future<launcher.LaunchResult> launchGame(Game game) async {
    final emulator = emulatorById(game.emulatorId);
    if (emulator == null) {
      return const launcher.LaunchResult.failure(
        launcher.LaunchFailureReason.executableNotFound,
        '',
      );
    }
    final result = await launcher.launchGame(
      game: game,
      emulator: emulator,
      paths: _paths,
    );
    if (result.isSuccess) {
      game.lastPlayedAt = DateTime.now();
      await _persist();
    }
    return result;
  }
}
