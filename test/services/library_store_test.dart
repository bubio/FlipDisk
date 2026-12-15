import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/models/window_state.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/library_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    store = LibraryStore(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('モデルのシリアライズ往復', () {
    test('Emulator: toJson -> fromJson -> toJson が一致', () {
      final emulator = Emulator(
        id: 'e1',
        name: 'Bubilator',
        executable: '/Applications/Bubilator.app',
        arguments: '--disk1 {rom}',
      );
      final json = emulator.toJson();
      final restored = Emulator.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('Game: coverImage / lastPlayedAt が値を持つ場合に一致', () {
      final game = Game(
        id: 'g1',
        title: 'Ys',
        romPath: '/roms/games/Ys.d88',
        coverImage: 'g1.png',
        emulatorId: 'e1',
        lastPlayedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      );
      final json = game.toJson();
      final restored = Game.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('Game: coverImage / lastPlayedAt が null の場合も一致', () {
      final game = Game(
        id: 'g2',
        title: 'No Cover',
        romPath: '/roms/games/nocover.d88',
        emulatorId: 'e1',
      );
      final json = game.toJson();
      expect(json['coverImage'], isNull);
      expect(json['lastPlayedAt'], isNull);
      final restored = Game.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('Emulator: paramDefs を含めて往復一致', () {
      final emulator = Emulator(
        id: 'e1',
        name: 'XM8',
        executable: '/Applications/XM8.app',
        arguments:
            '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
        paramDefs: [
          ParamDef(
            key: 'system',
            label: 'BASIC モード',
            type: ParamType.choice,
            choices: ['V1S', 'V1H', 'V2', 'N'],
            defaultValue: 'V2',
          ),
          ParamDef(
            key: 'bank1',
            label: 'ドライブ1 バンク',
            type: ParamType.bank,
            defaultValue: '0',
          ),
        ],
      );
      final json = emulator.toJson();
      final restored = Emulator.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('Emulator: v2 形式 JSON（paramDefs 無し）は空配列になる', () {
      final json = {
        'id': 'e1',
        'name': 'Bubilator',
        'executable': '/Applications/Bubilator.app',
        'arguments': '--disk1 {rom}',
      };
      final restored = Emulator.fromJson(json);
      expect(restored.paramDefs, isEmpty);
    });

    test('ParamDef: type に未知の文字列が入っていても text にフォールバックする', () {
      final json = {
        'key': 'foo',
        'label': 'Foo',
        'type': 'unknown_type',
        'choices': <String>[],
        'defaultValue': '',
      };
      final restored = ParamDef.fromJson(json);
      expect(restored.type, equals(ParamType.text));
    });

    test('Game: params を含めて往復一致', () {
      final game = Game(
        id: 'g1',
        title: 'アークス２',
        romPath: '/roms/games/arcus2.d88',
        emulatorId: 'e1',
        params: {'system': 'V2', 'bank1': '0', 'bank2': '1'},
      );
      final json = game.toJson();
      final restored = Game.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('Game: v2 形式 JSON（params 無し）は空 Map になる', () {
      final json = {
        'id': 'g1',
        'title': 'Ys',
        'romPath': '/roms/Ys.d88',
        'coverImage': null,
        'emulatorId': 'e1',
        'lastPlayedAt': null,
      };
      final restored = Game.fromJson(json);
      expect(restored.params, isEmpty);
    });

    test('LibraryData: ネストしたリストを含めて一致', () {
      final data = LibraryData(
        emulators: [
          Emulator(
            id: 'e1',
            name: 'Bubilator',
            executable: '/Applications/Bubilator.app',
            arguments: '--disk1 {rom}',
          ),
        ],
        games: [
          Game(
            id: 'g1',
            title: 'Ys',
            romPath: '/roms/Ys.d88',
            emulatorId: 'e1',
          ),
        ],
        selectedGameId: 'g1',
        sortKey: GameSortKey.title,
        sortAscending: true,
        soundEnabled: false,
      );
      final json = data.toJson();
      final restored = LibraryData.fromJson(json);
      expect(restored.toJson(), equals(json));
    });

    test('WindowState: toJson -> fromJson が一致', () {
      const state = WindowState(
        x: 120.5,
        y: 80,
        width: 1280,
        height: 720,
        maximized: true,
      );
      expect(WindowState.fromJson(state.toJson()), equals(state));
    });

    test('WindowState: 壊れた値は null になる', () {
      expect(WindowState.fromJson(null), isNull);
      expect(WindowState.fromJson('not a map'), isNull);
      expect(
        WindowState.fromJson({'x': 0, 'y': 0, 'width': 0, 'height': 720}),
        isNull,
      );
      expect(
        WindowState.fromJson({
          'x': double.nan,
          'y': 0,
          'width': 1280,
          'height': 720,
        }),
        isNull,
      );
    });

    test('LibraryData: ウィンドウ・スプリット状態を往復', () {
      final data = LibraryData(
        windowState: const WindowState(
          x: 10,
          y: 20,
          width: 1000,
          height: 700,
          maximized: true,
        ),
        sourcePaneWidth: 320,
        listFraction: 0.6,
      );
      final restored = LibraryData.fromJson(data.toJson());
      expect(restored.windowState, equals(data.windowState));
      expect(restored.sourcePaneWidth, 320);
      expect(restored.listFraction, 0.6);
    });

    test('LibraryData: ウィンドウ・スプリット状態の無い旧形式は既定値になる', () {
      final restored = LibraryData.fromJson({
        'emulators': <dynamic>[],
        'games': <dynamic>[],
      });
      expect(restored.windowState, isNull);
      expect(restored.sourcePaneWidth, LibraryData.defaultSourcePaneWidth);
      expect(restored.listFraction, LibraryData.defaultListFraction);
    });

    test('LibraryData: 範囲外のスプリット値は既定値に戻る', () {
      final restored = LibraryData.fromJson({
        'sourcePaneWidth': -5,
        'listFraction': 1.5,
      });
      expect(restored.sourcePaneWidth, LibraryData.defaultSourcePaneWidth);
      expect(restored.listFraction, LibraryData.defaultListFraction);
    });
  });

  group('LibraryStore', () {
    test('library.json が無ければ空データを返す', () async {
      final result = await store.load();
      expect(result.wasCorrupted, isFalse);
      expect(result.data.emulators, isEmpty);
      expect(result.data.games, isEmpty);
    });

    test('保存 -> 読込のラウンドトリップ', () async {
      final data = LibraryData(
        emulators: [
          Emulator(
            id: 'e1',
            name: 'Bubilator',
            executable: '/Applications/Bubilator.app',
            arguments: '--disk1 {rom}',
          ),
        ],
        games: [
          Game(
            id: 'g1',
            title: 'Ys',
            romPath: '/roms/Ys.d88',
            coverImage: 'g1.png',
            emulatorId: 'e1',
            lastPlayedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
          ),
        ],
        selectedGameId: 'g1',
        sortKey: GameSortKey.lastPlayed,
        sortAscending: false,
        soundEnabled: true,
      );

      await store.save(data);
      final result = await store.load();

      expect(result.wasCorrupted, isFalse);
      expect(result.data.toJson(), equals(data.toJson()));
      expect(await File('${tempDir.path}/library.json.tmp').exists(), isFalse);
    });

    test('破損 JSON を読むと .bak へ退避され空データが返る', () async {
      final libraryFile = paths.libraryFile;
      await libraryFile.writeAsString('{ this is not valid json');

      final result = await store.load();

      expect(result.wasCorrupted, isTrue);
      expect(result.data.emulators, isEmpty);
      expect(result.data.games, isEmpty);
      expect(await libraryFile.exists(), isFalse);
      final backup = File('${libraryFile.path}.bak');
      expect(await backup.exists(), isTrue);
      expect(await backup.readAsString(), equals('{ this is not valid json'));
    });

    test('library.json が無いときだけ isFirstRun が true になる', () async {
      final first = await store.load();
      expect(first.isFirstRun, isTrue);

      await store.save(LibraryData());

      final second = await store.load();
      expect(second.isFirstRun, isFalse);
    });
  });
}
