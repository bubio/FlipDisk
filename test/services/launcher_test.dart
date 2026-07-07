import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/launcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_launcher_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('executable が存在しない場合は executableNotFound を返す', () async {
    final emulator = Emulator(
      id: 'e1',
      name: 'Missing',
      executable: '${tempDir.path}/no-such-executable',
      arguments: '{rom}',
    );
    final game = Game(
      id: 'g1',
      title: 'Ys',
      romPath: '${tempDir.path}/Ys.d88',
      emulatorId: 'e1',
    );
    await File(game.romPath).writeAsString('dummy');

    final result = await launchGame(
      game: game,
      emulator: emulator,
      paths: paths,
    );

    expect(result.isSuccess, isFalse);
    expect(result.reason, LaunchFailureReason.executableNotFound);
    expect(result.path, emulator.executable);
  });

  test('romPath が存在しない場合は romNotFound を返す', () async {
    final executablePath = '${tempDir.path}/fake-emulator';
    await File(executablePath).writeAsString('#!/bin/sh\nexit 0\n');

    final emulator = Emulator(
      id: 'e1',
      name: 'Fake',
      executable: executablePath,
      arguments: '{rom}',
    );
    final game = Game(
      id: 'g1',
      title: 'Ys',
      romPath: '${tempDir.path}/missing.d88',
      emulatorId: 'e1',
    );

    final result = await launchGame(
      game: game,
      emulator: emulator,
      paths: paths,
    );

    expect(result.isSuccess, isFalse);
    expect(result.reason, LaunchFailureReason.romNotFound);
    expect(result.path, game.romPath);
  });
}
