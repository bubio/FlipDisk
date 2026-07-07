import 'dart:io';

import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/placeholder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late Game game;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'flipdisk_placeholder_test_',
    );
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    game = Game(
      id: 'game-1',
      title: 'Ys',
      romPath: '/roms/My Games/Ys.d88',
      emulatorId: 'e1',
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('{rom} は ROM ファイルの絶対パスへ展開される', () async {
    final args = await expandArguments(
      arguments: '--disk1 {rom}',
      game: game,
      paths: paths,
    );
    expect(args, ['--disk1', '/roms/My Games/Ys.d88']);
  });

  test('{rom_dir} は ROM の親ディレクトリへ展開される', () async {
    final args = await expandArguments(
      arguments: '--dir {rom_dir}',
      game: game,
      paths: paths,
    );
    expect(args, ['--dir', '/roms/My Games']);
  });

  test('{rom_name} は拡張子なしのファイル名へ展開される', () async {
    final args = await expandArguments(
      arguments: '--name {rom_name}',
      game: game,
      paths: paths,
    );
    expect(args, ['--name', 'Ys']);
  });

  test('{working_dir} は既定で rom_dir と同値へ展開される', () async {
    final args = await expandArguments(
      arguments: '--cwd {working_dir}',
      game: game,
      paths: paths,
    );
    expect(args, ['--cwd', '/roms/My Games']);
  });

  test('{save_dir} は saves/<game.id>/ へ展開され自動作成される', () async {
    final args = await expandArguments(
      arguments: '--save {save_dir}',
      game: game,
      paths: paths,
    );
    final expectedDir = Directory('${paths.savesDir.path}/${game.id}');
    expect(args, ['--save', expectedDir.absolute.path]);
    expect(await expectedDir.exists(), isTrue);
  });

  test('プレースホルダーを含まない引数はそのまま通る', () async {
    final args = await expandArguments(
      arguments: '--fullscreen --scale=2',
      game: game,
      paths: paths,
    );
    expect(args, ['--fullscreen', '--scale=2']);
  });

  test('スペースを含む展開結果も 1 引数のまま保たれる', () async {
    final args = await expandArguments(
      arguments: '{rom}',
      game: game,
      paths: paths,
    );
    expect(args, hasLength(1));
    expect(args.single, '/roms/My Games/Ys.d88');
  });

  test('未知のプレースホルダーが残っていると例外を投げる', () async {
    await expectLater(
      expandArguments(arguments: '--foo {foo}', game: game, paths: paths),
      throwsA(isA<UnknownPlaceholderException>()),
    );
  });
}
