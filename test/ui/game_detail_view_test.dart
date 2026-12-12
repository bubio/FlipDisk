import 'dart:io';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/detail/game_detail_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;
  late Game game;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_detail_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
    final romPath = '${tempDir.path}/Ys.d88';
    await File(romPath).writeAsString('dummy');
    final emulator = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
      paramDefs: [
        ParamDef(
          key: 'system',
          label: 'BASIC モード',
          type: ParamType.choice,
          choices: const ['V1S', 'V2'],
          defaultValue: 'V2',
        ),
      ],
    );
    game = await model.addGame(
      title: 'イース',
      romPath: romPath,
      emulatorId: emulator.id,
      params: {'system': 'V1S'},
      publisher: '日本ファルコム',
      genre: 'RPG',
      releaseYear: 1987,
      releaseMonth: 6,
      overview: '古代王国イースを巡る物語。',
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> pumpDetail(
    WidgetTester tester, {
    Size size = const Size(1400, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      CupertinoApp(
        key: ValueKey(size),
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showGameDetailView(
                  context: context,
                  model: model,
                  game: game,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('詳細画面にタイトル・メタデータ・起動パラメータを表示する', (tester) async {
    await pumpDetail(tester);

    // カバー未設定時はプレースホルダーにもタイトルが描画されるため 2 つ。
    expect(find.text('イース'), findsNWidgets(2));
    expect(find.textContaining('1987年06月'), findsOneWidget);
    expect(find.textContaining('日本ファルコム'), findsOneWidget);
    expect(find.textContaining('RPG'), findsOneWidget);
    expect(find.textContaining('BASIC モード  V1S'), findsOneWidget);
    expect(find.text('起動'), findsOneWidget);
    expect(find.text('編集'), findsOneWidget);
  });

  testWidgets('起動ボタンでゲームを起動し最終プレイ日時が更新される', (tester) async {
    await pumpDetail(tester);
    expect(model.games.single.lastPlayedAt, isNull);

    // 起動は実ファイル・実プロセスを伴うため runAsync で実ゾーンに抜ける。
    await tester.runAsync(() async {
      await tester.tap(find.text('起動'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(model.games.single.lastPlayedAt, isNotNull);
  });

  testWidgets('最小ウィンドウサイズでも説明文が高さ制限されレイアウトが崩れない', (tester) async {
    game.title = 'とても長いタイトルのレトロゲーム' * 4;
    game.overview = List.filled(60, '長い説明文がここに入ります。').join();

    // 最小サイズ（縦積みレイアウト）と、横並びに切り替わる幅の両方を確認する。
    for (final size in const [
      Size(720, 540),
      Size(760, 540),
      Size(1400, 540),
    ]) {
      await pumpDetail(tester, size: size);
      expect(tester.takeException(), isNull, reason: '$size でレイアウトエラー');
      expect(find.text('起動'), findsOneWidget);
      expect(find.text('編集'), findsOneWidget);
    }
  });

  testWidgets('Esc で棚へ戻る', (tester) async {
    await pumpDetail(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('イース'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });
}
