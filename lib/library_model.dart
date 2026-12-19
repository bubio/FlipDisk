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
import 'services/rom_path.dart';
import 'services/search.dart';

const _uuid = Uuid();

/// 同じ ROM Path が既に登録されているときに [LibraryModel.addGame] /
/// [LibraryModel.updateGame] が投げる例外。エミュレーターが違っていても
/// 重複とみなす（同じ ROM Path は同じゲーム）。
class DuplicateRomPathException implements Exception {
  const DuplicateRomPathException(this.existing);

  final Game existing;

  @override
  String toString() => 'DuplicateRomPathException: ${existing.romPath}';
}

/// アプリ全体の状態を保持する ChangeNotifier。変更のたびに即時保存する
/// （仕様書 §6.3）。
class LibraryModel extends ChangeNotifier {
  LibraryModel._(this._paths, this._store, this._data) {
    final selected = _data.selectedGameId;
    if (selected != null) {
      _selectedGameIds.add(selected);
      _activeGameId = selected;
      _anchorGameId = selected;
    }
  }

  final AppPaths _paths;
  final LibraryStore _store;
  final LibraryData _data;

  /// 一覧の複数選択状態。リード（フローの中央）とシフト選択の起点も持つ。
  /// 保存するのは最後に明示的に選んだゲームだけ（`library.json` の
  /// `selectedGameId`）。
  final Set<String> _selectedGameIds = {};
  String? _activeGameId;
  String? _anchorGameId;

  /// 絞り込みで選択が隠れたときに先頭を仮選択している状態。
  /// 元の選択が再び表示されたら復元する。
  bool _selectionIsFallback = false;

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

  /// フローの中央に表示する選択ゲーム。
  String? get selectedGameId => _activeGameId;
  Set<String> get selectedGameIds => Set.unmodifiable(_selectedGameIds);
  List<Game> get selectedGames => List.unmodifiable(
    games.where((game) => _selectedGameIds.contains(game.id)),
  );
  bool isGameSelected(String id) => _selectedGameIds.contains(id);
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

  /// [romPath] と同じファイルを指す既存ゲームを返す（無ければ null）。
  /// [excludingGameId] は編集時に自分自身を除外するために使う。
  Game? findGameByRomPath(String romPath, {String? excludingGameId}) {
    final key = romPathIdentity(romPath);
    if (key.isEmpty) return null;
    for (final game in _data.games) {
      if (game.id == excludingGameId) continue;
      if (romPathIdentity(game.romPath) == key) return game;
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
    DateTime? lastPlayedAt,
    String? coverImage,
  }) async {
    final duplicate = findGameByRomPath(romPath);
    if (duplicate != null) {
      throw DuplicateRomPathException(duplicate);
    }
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
      lastPlayedAt: lastPlayedAt,
      coverImage: coverImage,
    );
    _data.games.add(game);
    await _persist();
    return game;
  }

  /// フォルダ一括取込用の一括追加（仕様書 §4.1.2）。既登録の romPath
  /// （正規化した絶対パスが一致）はスキップする。追加が 1 件も無い場合を除き、
  /// `_persist()` は最後に 1 回だけ呼ぶ（→ 開発計画書 §2 注意点 12）。
  Future<({int added, int skipped})> addGames({
    required String emulatorId,
    required List<({String title, String romPath, Map<String, String> params})>
    entries,
  }) async {
    final existingPaths = _data.games
        .map((g) => romPathIdentity(g.romPath))
        .toSet();
    var added = 0;
    var skipped = 0;
    for (final entry in entries) {
      if (!existingPaths.add(romPathIdentity(entry.romPath))) {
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
    final duplicate = findGameByRomPath(game.romPath, excludingGameId: game.id);
    if (duplicate != null) {
      throw DuplicateRomPathException(duplicate);
    }
    _data.games[index] = game;
    await _persist();
  }

  /// 一括編集で書き換えた [games]（ライブラリ内の同じインスタンス）を、
  /// 1 回の保存でまとめて反映する。ROM パスは変えないので重複検査はしない。
  Future<void> updateGames(Iterable<Game> games) async {
    for (final game in games) {
      final index = _data.games.indexWhere((g) => g.id == game.id);
      if (index != -1) _data.games[index] = game;
    }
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
    _selectedGameIds.remove(id);
    if (_anchorGameId == id) {
      _anchorGameId = _selectedGameIds.isEmpty ? null : _activeGameId;
    }
    if (_activeGameId == id) {
      _activeGameId = _selectedGameIds.isEmpty ? null : _selectedGameIds.last;
      _anchorGameId = _activeGameId;
    }
    if (_data.selectedGameId == id) {
      _data.selectedGameId = _activeGameId;
    }
    _selectionIsFallback = false;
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

  /// 1 件だけを選択する。複数選択は解除される。
  /// 選択位置はメモリ上のみ更新し、保存はアプリ終了時にまとめて行う
  /// （キー連打のたびに library.json 全体を書き直さないため）。
  Future<void> setSelectedGameId(String? id) async {
    if (id == null) {
      if (_selectedGameIds.isEmpty &&
          _activeGameId == null &&
          _anchorGameId == null &&
          _data.selectedGameId == null) {
        return;
      }
      _selectedGameIds.clear();
      _activeGameId = null;
      _anchorGameId = null;
      _selectionIsFallback = false;
      _data.selectedGameId = null;
      notifyListeners();
      return;
    }
    final unchanged =
        _selectedGameIds.length == 1 &&
        _selectedGameIds.contains(id) &&
        _activeGameId == id &&
        _anchorGameId == id &&
        !_selectionIsFallback &&
        _data.selectedGameId == id;
    if (unchanged) return;
    _selectedGameIds
      ..clear()
      ..add(id);
    _activeGameId = id;
    _anchorGameId = id;
    _selectionIsFallback = false;
    _data.selectedGameId = id;
    notifyListeners();
  }

  /// Cmd / Ctrl + クリック: 1 件の選択を切り替える。
  /// すべて外れてしまう場合だけは、選択を空にせずそのまま残す。
  Future<void> toggleGameSelection(String id, List<Game> visibleGames) async {
    if (!_selectedGameIds.contains(id)) {
      _selectedGameIds.add(id);
      _activeGameId = id;
      _anchorGameId = id;
      _selectionIsFallback = false;
      _data.selectedGameId = id;
      notifyListeners();
      return;
    }
    if (_selectedGameIds.length <= 1) return;
    _selectedGameIds.remove(id);
    _selectionIsFallback = false;
    if (_activeGameId == id) {
      _activeGameId =
          _neighborSelectedId(visibleGames, id) ?? _selectedGameIds.last;
      _data.selectedGameId = _activeGameId;
    }
    if (_anchorGameId == id) {
      _anchorGameId = _activeGameId;
    }
    notifyListeners();
  }

  String? _neighborSelectedId(List<Game> visibleGames, String removedId) {
    final index = visibleGames.indexWhere((game) => game.id == removedId);
    if (index == -1) return null;
    for (var i = index - 1; i >= 0; i--) {
      if (_selectedGameIds.contains(visibleGames[i].id)) {
        return visibleGames[i].id;
      }
    }
    for (var i = index + 1; i < visibleGames.length; i++) {
      if (_selectedGameIds.contains(visibleGames[i].id)) {
        return visibleGames[i].id;
      }
    }
    return null;
  }

  /// Shift + クリック: 起点（アンカー）から [id] までを連続選択する。
  Future<void> selectGameRange(List<Game> visibleGames, String id) async {
    final clickedIndex = visibleGames.indexWhere((game) => game.id == id);
    if (clickedIndex == -1) return;
    var anchorIndex = visibleGames.indexWhere(
      (game) => game.id == _anchorGameId,
    );
    if (anchorIndex == -1) {
      anchorIndex = visibleGames.indexWhere((game) => game.id == _activeGameId);
    }
    if (anchorIndex == -1) anchorIndex = clickedIndex;
    _anchorGameId = visibleGames[anchorIndex].id;
    final start = anchorIndex < clickedIndex ? anchorIndex : clickedIndex;
    final end = anchorIndex > clickedIndex ? anchorIndex : clickedIndex;
    final nextIds = visibleGames
        .sublist(start, end + 1)
        .map((game) => game.id)
        .toSet();
    final unchanged =
        !_selectionIsFallback &&
        _activeGameId == id &&
        _selectedGameIds.length == nextIds.length &&
        _selectedGameIds.containsAll(nextIds);
    if (unchanged) return;
    _selectedGameIds
      ..clear()
      ..addAll(nextIds);
    _activeGameId = id;
    _selectionIsFallback = false;
    _data.selectedGameId = id;
    notifyListeners();
  }

  /// 表示中のゲームをすべて選択する（Cmd / Ctrl + A）。
  Future<void> selectAllGames(List<Game> visibleGames) async {
    if (visibleGames.isEmpty) return;
    final nextIds = visibleGames.map((game) => game.id).toSet();
    final nextActive = _activeGameId != null && nextIds.contains(_activeGameId)
        ? _activeGameId!
        : visibleGames.first.id;
    final nextAnchor = _anchorGameId != null && nextIds.contains(_anchorGameId)
        ? _anchorGameId!
        : nextActive;
    final unchanged =
        !_selectionIsFallback &&
        _activeGameId == nextActive &&
        _anchorGameId == nextAnchor &&
        _selectedGameIds.length == nextIds.length &&
        _selectedGameIds.containsAll(nextIds);
    if (unchanged) return;
    _selectedGameIds
      ..clear()
      ..addAll(nextIds);
    _activeGameId = nextActive;
    _anchorGameId = nextAnchor;
    _selectionIsFallback = false;
    _data.selectedGameId = nextActive;
    notifyListeners();
  }

  /// 絞り込み・検索・並び替えの結果に選択を合わせる。
  /// 選択が結果から消えたときは、保存済みの選択が戻ってきていれば復元し、
  /// そうでなければ先頭を仮選択する。
  Future<void> reconcileSelection(List<Game> visibleGames) async {
    if (visibleGames.isEmpty) {
      if (_selectedGameIds.isEmpty &&
          _activeGameId == null &&
          _anchorGameId == null &&
          !_selectionIsFallback) {
        return;
      }
      _selectedGameIds.clear();
      _activeGameId = null;
      _anchorGameId = null;
      _selectionIsFallback = false;
      notifyListeners();
      return;
    }

    final visibleIds = visibleGames.map((game) => game.id).toSet();
    if (_selectionIsFallback) {
      final persisted = _data.selectedGameId;
      if (persisted != null && visibleIds.contains(persisted)) {
        _selectedGameIds
          ..clear()
          ..add(persisted);
        _activeGameId = persisted;
        _anchorGameId = persisted;
        _selectionIsFallback = false;
        notifyListeners();
        return;
      }
      final stillVisible =
          _selectedGameIds.isNotEmpty &&
          _selectedGameIds.every(visibleIds.contains) &&
          _activeGameId != null &&
          visibleIds.contains(_activeGameId);
      if (!stillVisible) {
        final firstId = visibleGames.first.id;
        _selectedGameIds
          ..clear()
          ..add(firstId);
        _activeGameId = firstId;
        _anchorGameId = firstId;
        notifyListeners();
      }
      return;
    }

    final nextSelected = _selectedGameIds.where(visibleIds.contains).toSet();
    if (nextSelected.isEmpty) {
      final persisted = _data.selectedGameId;
      if (persisted != null && visibleIds.contains(persisted)) {
        nextSelected.add(persisted);
      } else {
        nextSelected.add(visibleGames.first.id);
        _selectionIsFallback = true;
      }
    }
    final nextActive = nextSelected.contains(_activeGameId)
        ? _activeGameId!
        : nextSelected.contains(_data.selectedGameId)
        ? _data.selectedGameId!
        : visibleGames.firstWhere((game) => nextSelected.contains(game.id)).id;
    final nextAnchor = nextSelected.contains(_anchorGameId)
        ? _anchorGameId!
        : nextActive;
    final unchanged =
        _selectedGameIds.length == nextSelected.length &&
        _selectedGameIds.containsAll(nextSelected) &&
        _activeGameId == nextActive &&
        _anchorGameId == nextAnchor;
    if (unchanged) return;
    _selectedGameIds
      ..clear()
      ..addAll(nextSelected);
    _activeGameId = nextActive;
    _anchorGameId = nextAnchor;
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
