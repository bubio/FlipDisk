import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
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

  test('launchMode=url でも executable 不在なら executableNotFound', () async {
    final emulator = Emulator(
      id: 'e1',
      name: 'Bubilator88',
      executable: '${tempDir.path}/Missing.app',
      arguments: 'bubilator88://boot?disk0={rom}',
      launchMode: LaunchMode.url,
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
  });

  test('launchMode=url で executable/rom が揃えば URL 起動が成功する', () async {
    // executable の存在チェックを通すためのダミー .app ディレクトリ。
    final appDir = Directory('${tempDir.path}/Bubilator88.app');
    await appDir.create();
    final emulator = Emulator(
      id: 'e1',
      name: 'Bubilator88',
      executable: appDir.path,
      arguments: 'bubilator88://boot?arg=-{system}&arg={rom}',
      launchMode: LaunchMode.url,
      paramDefs: [
        ParamDef(
          key: 'system',
          label: 'BASIC モード',
          type: ParamType.choice,
          choices: ['V1S', 'V2'],
          defaultValue: 'V2',
        ),
      ],
    );
    final game = Game(
      id: 'g1',
      title: 'Ys',
      romPath: '${tempDir.path}/Ys.d88',
      emulatorId: 'e1',
    );
    await File(game.romPath).writeAsString('dummy');

    // 実際の `open` を呼ぶとハンドラ登録済みの Bubilator が起動してしまうため、
    // URL を記録するだけのダミーに差し替える（テストがユーザーの作業を邪魔しない）。
    String? openedUrl;
    final result = await launchGame(
      game: game,
      emulator: emulator,
      paths: paths,
      openUrl: (url) async => openedUrl = url,
    );

    expect(result.isSuccess, isTrue);
    expect(
      openedUrl,
      'bubilator88://boot?'
      'arg=-V2&arg=${Uri.encodeComponent(game.romPath)}',
    );
  }, testOn: 'mac-os');
}
