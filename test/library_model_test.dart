import 'dart:io';

import 'package:flipdisk/i18n/app_strings.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/app_theme.dart';
import 'package:flipdisk/models/window_state.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/default_emulator.dart';
import 'package:flipdisk/services/launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_model_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('エミュレータの追加・更新・削除が永続化される', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    expect(model.emulators, hasLength(1));

    await model.updateEmulator(
      Emulator(
        id: emulator.id,
        name: 'Renamed',
        executable: emulator.executable,
        arguments: emulator.arguments,
      ),
    );
    expect(model.emulators.single.name, 'Renamed');

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.emulators.single.name, 'Renamed');

    await model.deleteEmulator(emulator.id);
    expect(model.emulators, isEmpty);
  });

  test('カバー画像を設定すると covers/ へコピーされ、変更すると旧ファイルが消える', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final game = await model.addGame(
      title: 'Ys',
      romPath: '${tempDir.path}/Ys.d88',
      emulatorId: emulator.id,
    );

    final sourceA = File('${tempDir.path}/cover_a.png');
    await sourceA.writeAsBytes([1, 2, 3]);
    await model.setCoverImage(game.id, sourceA.path);

    final expectedCoverName = '${game.id}.png';
    expect(model.games.single.coverImage, expectedCoverName);
    final coverFile = File('${paths.coversDir.path}/$expectedCoverName');
    expect(await coverFile.exists(), isTrue);
    expect(await coverFile.readAsBytes(), [1, 2, 3]);

    final sourceB = File('${tempDir.path}/cover_b.jpg');
    await sourceB.writeAsBytes([4, 5, 6]);
    await model.setCoverImage(game.id, sourceB.path);

    expect(await coverFile.exists(), isFalse);
    final newCoverFile = File('${paths.coversDir.path}/${game.id}.jpg');
    expect(await newCoverFile.exists(), isTrue);
  });

  test('ゲーム削除時に covers/ の画像も削除される', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final game = await model.addGame(
      title: 'Ys',
      romPath: '${tempDir.path}/Ys.d88',
      emulatorId: emulator.id,
    );
    final source = File('${tempDir.path}/cover.png');
    await source.writeAsBytes([1, 2, 3]);
    await model.setCoverImage(game.id, source.path);
    final coverFile = File('${paths.coversDir.path}/${game.id}.png');
    expect(await coverFile.exists(), isTrue);

    await model.deleteGame(game.id);

    expect(model.games, isEmpty);
    expect(await coverFile.exists(), isFalse);
  });

  test('ゲーム削除時に登録元の ZIP パッケージは削除せず、カバーだけ削除する', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final zipFile = File('${tempDir.path}/Imported Game.zip');
    await zipFile.writeAsBytes([1, 2, 3]);
    final coverFile = File('${paths.coversDir.path}/imported_cover.png');
    await coverFile.writeAsBytes([4, 5, 6]);
    final game = await model.addGame(
      title: 'Imported',
      romPath: zipFile.path,
      emulatorId: emulator.id,
      coverImage: 'imported_cover.png',
    );

    await model.deleteGame(game.id);

    expect(model.games, isEmpty);
    expect(await zipFile.exists(), isTrue);
    expect(await coverFile.exists(), isFalse);
  });

  test('ゲーム削除時に元の ROM ファイルは削除しない', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final romFile = File('${tempDir.path}/UserGame.d88');
    await romFile.writeAsBytes([1, 2, 3]);
    final game = await model.addGame(
      title: 'UserGame',
      romPath: romFile.path,
      emulatorId: emulator.id,
    );

    await model.deleteGame(game.id);

    expect(model.games, isEmpty);
    expect(await romFile.exists(), isTrue);
  });

  test('launchGame 成功時に lastPlayedAt が更新され保存される', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: 'launched {rom}',
    );
    final romFile = File('${tempDir.path}/Ys.d88');
    await romFile.writeAsString('dummy');
    final game = await model.addGame(
      title: 'Ys',
      romPath: romFile.path,
      emulatorId: emulator.id,
    );

    final result = await model.launchGame(game);

    expect(result.isSuccess, isTrue);
    expect(model.games.single.lastPlayedAt, isNotNull);

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.games.single.lastPlayedAt, isNotNull);
  });

  test('addGames: 一括追加し、既登録の romPath はスキップして保存は 1 回だけ', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final existing = await model.addGame(
      title: '既存',
      romPath: '${tempDir.path}/existing.d88',
      emulatorId: emulator.id,
    );

    final result = await model.addGames(
      emulatorId: emulator.id,
      entries: [
        (
          title: '新規A',
          romPath: '${tempDir.path}/a.d88',
          params: <String, String>{},
        ),
        (title: '重複', romPath: existing.romPath, params: <String, String>{}),
        (
          title: '新規B',
          romPath: '${tempDir.path}/b.d88',
          params: {'bank1': '0'},
        ),
      ],
    );

    expect(result.added, 2);
    expect(result.skipped, 1);
    expect(model.games, hasLength(3));
    final gameB = model.games.firstWhere((g) => g.title == '新規B');
    expect(gameB.params['bank1'], '0');

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.games, hasLength(3));
  });

  test('同じ romPath のゲームはエミュレーターが違っても重複登録できない', () async {
    final xm8 = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final m88 = await model.addEmulator(
      name: 'M88',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final romPath = '${tempDir.path}/Ys.d88';
    final existing = await model.addGame(
      title: 'Ys',
      romPath: romPath,
      emulatorId: xm8.id,
    );

    await expectLater(
      model.addGame(title: 'Ys (M88)', romPath: romPath, emulatorId: m88.id),
      throwsA(
        isA<DuplicateRomPathException>().having(
          (e) => e.existing.id,
          'existing.id',
          existing.id,
        ),
      ),
    );
    // 表記揺れ（`./` を含むパス）も同じファイルとして重複扱い。
    await expectLater(
      model.addGame(
        title: 'Ys (variant)',
        romPath: '${tempDir.path}/./Ys.d88',
        emulatorId: m88.id,
      ),
      throwsA(isA<DuplicateRomPathException>()),
    );
    expect(model.games, hasLength(1));
  });

  test('updateGame: 他のゲームと同じ romPath には変更できないが、自分のパスは維持できる', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final a = await model.addGame(
      title: 'A',
      romPath: '${tempDir.path}/a.d88',
      emulatorId: emulator.id,
    );
    final b = await model.addGame(
      title: 'B',
      romPath: '${tempDir.path}/b.d88',
      emulatorId: emulator.id,
    );

    b.romPath = a.romPath;
    await expectLater(
      model.updateGame(b),
      throwsA(isA<DuplicateRomPathException>()),
    );

    b.romPath = '${tempDir.path}/b.d88';
    b.title = 'B2';
    await model.updateGame(b);
    expect(model.games.firstWhere((g) => g.id == b.id).title, 'B2');
  });

  test('addGames: 表記揺れの romPath も既登録としてスキップする', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    await model.addGame(
      title: '既存',
      romPath: '${tempDir.path}/existing.d88',
      emulatorId: emulator.id,
    );

    final result = await model.addGames(
      emulatorId: emulator.id,
      entries: [
        (
          title: '重複',
          romPath: '${tempDir.path}/./existing.d88',
          params: <String, String>{},
        ),
        (
          title: '新規',
          romPath: '${tempDir.path}/new.d88',
          params: <String, String>{},
        ),
        (
          title: 'バッチ内重複',
          romPath: '${tempDir.path}/new.d88',
          params: <String, String>{},
        ),
      ],
    );

    expect(result.added, 1);
    expect(result.skipped, 2);
    expect(model.games, hasLength(2));
  });

  test('addGames: 追加が 0 件なら保存されない（library.json は更新されない）', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final existing = await model.addGame(
      title: '既存',
      romPath: '${tempDir.path}/existing.d88',
      emulatorId: emulator.id,
    );
    final libraryFile = paths.libraryFile;
    final beforeModified = await libraryFile.lastModified();

    final result = await model.addGames(
      emulatorId: emulator.id,
      entries: [
        (title: '重複', romPath: existing.romPath, params: <String, String>{}),
      ],
    );

    expect(result.added, 0);
    expect(result.skipped, 1);
    expect(await libraryFile.lastModified(), beforeModified);
  });

  test('ウィンドウ・スプリット状態が保存され、読み込みで復元される', () async {
    const windowState = WindowState(
      x: 40,
      y: 60,
      width: 1100,
      height: 760,
      maximized: true,
    );
    model.updateWindowState(windowState);
    await model.setSourcePaneWidth(320);
    await model.setListFraction(0.6);
    await model.persistNow();

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.windowState, equals(windowState));
    expect(reloaded.sourcePaneWidth, 320);
    expect(reloaded.listFraction, 0.6);
  });

  test('表示言語が保存され、読み込みで復元される', () async {
    expect(model.language, AppLanguage.ja);
    await model.setLanguage(AppLanguage.en);

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.language, AppLanguage.en);
  });

  test('外観設定が保存され、読み込みで復元される', () async {
    expect(model.themeMode, AppThemeMode.system);
    await model.setThemeMode(AppThemeMode.dark);

    final reloaded = await LibraryModel.loadFrom(paths);
    expect(reloaded.themeMode, AppThemeMode.dark);
  });

  test('launchGame は ROM が存在しない場合 romNotFound を返す', () async {
    final emulator = await model.addEmulator(
      name: 'TestEcho',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final game = await model.addGame(
      title: 'Ys',
      romPath: '${tempDir.path}/missing.d88',
      emulatorId: emulator.id,
    );

    final result = await model.launchGame(game);

    expect(result.isSuccess, isFalse);
    expect(result.reason, LaunchFailureReason.romNotFound);
    expect(model.games.single.lastPlayedAt, isNull);
  });

  test('初回起動時だけ既定のエミュレータが登録される', () async {
    final seeded = await LibraryModel.loadFrom(
      paths,
      seedEmulator: () =>
          buildDefaultEmulator(TargetPlatform.macOS, id: 'seed'),
    );
    expect(seeded.emulators, hasLength(1));
    expect(seeded.emulators.single.id, 'seed');

    await seeded.deleteEmulator('seed');
    final reloaded = await LibraryModel.loadFrom(
      paths,
      seedEmulator: () =>
          buildDefaultEmulator(TargetPlatform.macOS, id: 'seed'),
    );
    expect(reloaded.emulators, isEmpty);
  });

  test('library.json が破損しているときも既定のエミュレータを登録する', () async {
    await File(paths.libraryFile.path).writeAsString('{broken');

    final seeded = await LibraryModel.loadFrom(
      paths,
      seedEmulator: () =>
          buildDefaultEmulator(TargetPlatform.linux, id: 'seed'),
    );

    expect(seeded.emulators.single.name, 'XM8M');
  });
}
