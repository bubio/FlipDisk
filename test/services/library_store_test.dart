import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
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
        sortOrder: SortOrder.title,
        soundEnabled: false,
      );
      final json = data.toJson();
      final restored = LibraryData.fromJson(json);
      expect(restored.toJson(), equals(json));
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
        sortOrder: SortOrder.recentlyPlayed,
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
  });
}
