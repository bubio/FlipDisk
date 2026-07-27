import 'dart:io';

import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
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

  test('未知のプレースホルダーが残っていると例外を投げる（paramDefs が空）', () async {
    await expectLater(
      expandArguments(arguments: '--foo {foo}', game: game, paths: paths),
      throwsA(isA<UnknownPlaceholderException>()),
    );
  });

  test('未知のプレースホルダーが残っていると例外を投げる（paramDefs がある）', () async {
    await expectLater(
      expandArguments(
        arguments: '--foo {foo}',
        game: game,
        paths: paths,
        paramDefs: [
          ParamDef(key: 'system', label: 'System', type: ParamType.text),
        ],
      ),
      throwsA(isA<UnknownPlaceholderException>()),
    );
  });

  group('ゲーム別パラメータの展開', () {
    final paramDefs = [
      ParamDef(
        key: 'system',
        label: 'BASIC モード',
        type: ParamType.choice,
        choices: ['V1S', 'V1H', 'V2', 'N'],
        defaultValue: 'V2',
      ),
      ParamDef(
        key: 'clock',
        label: 'CPU クロック',
        type: ParamType.choice,
        choices: ['4', '8', '8H'],
        defaultValue: '4',
      ),
      ParamDef(
        key: 'bank1',
        label: 'ドライブ1 バンク',
        type: ParamType.bank,
        defaultValue: '0',
      ),
      ParamDef(
        key: 'bank2',
        label: 'ドライブ2 バンク',
        type: ParamType.bank,
        defaultValue: '',
      ),
    ];

    test('params の値が使われる', () async {
      final customGame = Game(
        id: 'game-2',
        title: 'Arcus2',
        romPath: '/roms/Arcus2.d88',
        emulatorId: 'e1',
        params: {'system': 'V1S', 'bank1': '0', 'bank2': '1'},
      );
      final args = await expandArguments(
        arguments: '--system {system} {rom}#{bank1} {rom}#{bank2}',
        game: customGame,
        paths: paths,
        paramDefs: paramDefs,
      );
      expect(args, [
        '--system',
        'V1S',
        '/roms/Arcus2.d88#0',
        '/roms/Arcus2.d88#1',
      ]);
    });

    test('未設定時は defaultValue にフォールバックする', () async {
      final args = await expandArguments(
        arguments: '--system {system}',
        game: game,
        paths: paths,
        paramDefs: paramDefs,
      );
      expect(args, ['--system', 'V2']);
    });

    test('空値トークン省略: {rom}#{bank2} が bank2 空文字で丸ごと消える', () async {
      final args = await expandArguments(
        arguments: '--system {system} {rom}#{bank1} {rom}#{bank2}',
        game: game,
        paths: paths,
        paramDefs: paramDefs,
      );
      expect(args, ['--system', 'V2', '/roms/My Games/Ys.d88#0']);
    });

    test('仕様書 §8.1 の展開例（既定値のみ）', () async {
      final args = await expandArguments(
        arguments:
            '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
        game: game,
        paths: paths,
        paramDefs: paramDefs,
      );
      expect(args, [
        '--system',
        'V2',
        '--clock',
        '4',
        '/roms/My Games/Ys.d88#0',
      ]);
    });
  });

  group('validateParamDefs', () {
    ParamDef textParam(String key, {String defaultValue = ''}) => ParamDef(
      key: key,
      label: key,
      type: ParamType.text,
      defaultValue: defaultValue,
    );

    test('問題がなければ空リストを返す', () {
      final errors = validateParamDefs([textParam('foo')]);
      expect(errors, isEmpty);
    });

    test('予約語は禁止される', () {
      final errors = validateParamDefs([textParam('rom')]);
      expect(errors, isNotEmpty);
    });

    test('key の形式違反（記号・空白を含む）は禁止される', () {
      final errors = validateParamDefs([textParam('foo-bar')]);
      expect(errors, isNotEmpty);
    });

    test('key の重複は禁止される', () {
      final errors = validateParamDefs([textParam('foo'), textParam('foo')]);
      expect(errors, isNotEmpty);
    });

    test('choice 型は choices が空だとエラー', () {
      final errors = validateParamDefs([
        ParamDef(
          key: 'system',
          label: 'System',
          type: ParamType.choice,
          defaultValue: 'V2',
        ),
      ]);
      expect(errors, isNotEmpty);
    });

    test('choice 型は defaultValue が choices に無いとエラー', () {
      final errors = validateParamDefs([
        ParamDef(
          key: 'system',
          label: 'System',
          type: ParamType.choice,
          choices: ['V1S', 'V2'],
          defaultValue: 'N',
        ),
      ]);
      expect(errors, isNotEmpty);
    });
  });

  group('buildLaunchUrl（カスタム URL スキーム展開）', () {
    // Bubilator88 のリファレンス設定相当（仕様書 §8.2）。引数書式は QUASI88 互換で、
    // argv 1 要素を arg クエリ項目 1 個で表す（順序が意味を持つ）。イメージ番号を
    // 省略すると複数面 d88 の drive 1:/2: 割り当ては受け側が自動で行うので、
    // bank/disk1 のパラメータは持たない。
    const bubilatorTemplate =
        'bubilator88://boot?arg=-{system}&arg=-{clock}mhz&arg={rom}';
    final bubilatorParamDefs = [
      ParamDef(
        key: 'system',
        label: 'BASIC モード',
        type: ParamType.choice,
        choices: ['V1S', 'V1H', 'V2', 'N'],
        defaultValue: 'V2',
      ),
      ParamDef(
        key: 'clock',
        label: 'CPU クロック',
        type: ParamType.choice,
        choices: ['4', '8', '8H'],
        defaultValue: '4',
      ),
    ];

    test('既定値のみ: argv の順序を保ったまま option → rom の順に並ぶ', () async {
      final url = await buildLaunchUrl(
        template: bubilatorTemplate,
        game: game,
        paths: paths,
        paramDefs: bubilatorParamDefs,
      );
      // 受け側は arg の出現順を argv として読むので、順序まで含めて検証する。
      // rom のスペースは %20（x-www-form-urlencoded の + ではない）。これは
      // 受け側 URLComponents が + を空白へ戻さない越境バグ対策の要点。
      expect(
        url,
        'bubilator88://boot?arg=-V2&arg=-4mhz'
        '&arg=%2Froms%2FMy%20Games%2FYs.d88',
      );
      expect(url, isNot(contains('+')));
    });

    test('空の choice パラメータはその arg 要素ごと消える（受け側は現設定を維持）',
        () async {
      final emptyClockGame = Game(
        id: 'g-3',
        title: 'Ys',
        romPath: '/roms/Ys.d88',
        emulatorId: 'e1',
        params: {'system': 'V1H', 'clock': ''},
      );
      final url = await buildLaunchUrl(
        template: bubilatorTemplate,
        game: emptyClockGame,
        paths: paths,
        paramDefs: bubilatorParamDefs,
      );
      expect(url, 'bubilator88://boot?arg=-V1H&arg=%2Froms%2FYs.d88');
    });

    test('日本語 + スペースパスが %E.. と %20 で percent-encode される', () async {
      final jpGame = Game(
        id: 'g-jp',
        title: 'イース II',
        romPath: '/Volumes/CrucialX6/roms/PC88/TEST/イース II.d88',
        emulatorId: 'e1',
      );
      final url = await buildLaunchUrl(
        template: 'bubilator88://boot?disk0={rom}',
        game: jpGame,
        paths: paths,
      );
      expect(url, contains('%E3%82%A4%E3%83%BC%E3%82%B9')); // イース
      expect(url, contains('%20'));
      expect(url, isNot(contains('+')));
    });

    test('params の system/clock が反映される', () async {
      final customGame = Game(
        id: 'g-2',
        title: 'Sorcerian',
        romPath: '/roms/sorcerian_a.d88',
        emulatorId: 'e1',
        params: {'system': 'V1H', 'clock': '8'},
      );
      final url = await buildLaunchUrl(
        template: bubilatorTemplate,
        game: customGame,
        paths: paths,
        paramDefs: bubilatorParamDefs,
      );
      expect(
        url,
        'bubilator88://boot?arg=-V1H&arg=-8mhz&arg=%2Froms%2Fsorcerian_a.d88',
      );
    });

    test('イメージ番号を明示したい場合は text パラメータを足せる', () async {
      // 受け側は「ファイル名の直後に続く数値 = イメージ番号（1 始まり）」と読む。
      const template =
          'bubilator88://boot?arg=-{system}&arg={rom}&arg={image0}&arg={image1}';
      final paramDefs = [
        ParamDef(
          key: 'system',
          label: 'BASIC モード',
          type: ParamType.choice,
          choices: ['V1S', 'V1H', 'V2', 'N'],
          defaultValue: 'V2',
        ),
        ParamDef(key: 'image0', label: 'ドライブ1 イメージ番号', type: ParamType.text),
        ParamDef(key: 'image1', label: 'ドライブ2 イメージ番号', type: ParamType.text),
      ];
      final multiGame = Game(
        id: 'g-4',
        title: 'Xanadu',
        romPath: '/roms/xanadu.d88',
        emulatorId: 'e1',
        params: {'system': 'V2', 'image0': '2', 'image1': '4'},
      );
      final url = await buildLaunchUrl(
        template: template,
        game: multiGame,
        paths: paths,
        paramDefs: paramDefs,
      );
      expect(
        url,
        'bubilator88://boot?arg=-V2&arg=%2Froms%2Fxanadu.d88&arg=2&arg=4',
      );
    });

    test('クエリの無いテンプレートは scheme://host をそのまま返す', () async {
      final url = await buildLaunchUrl(
        template: 'myapp://launch',
        game: game,
        paths: paths,
      );
      expect(url, 'myapp://launch');
    });

    test('未知のプレースホルダーは例外を投げる', () async {
      await expectLater(
        buildLaunchUrl(template: 'x://y?a={unknown}', game: game, paths: paths),
        throwsA(isA<UnknownPlaceholderException>()),
      );
    });
  });
}
