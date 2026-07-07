import 'dart:io';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/launcher.dart';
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
}
