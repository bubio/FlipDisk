import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
import 'package:flipdisk/ui/dialogs/game_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpHost(
  WidgetTester tester,
  LibraryModel model,
  void Function(BuildContext) openDialog,
) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    CupertinoApp(
      home: Builder(
        builder: (context) => CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              onPressed: () => openDialog(context),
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

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;
  late Emulator xm8;
  late Emulator other;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'flipdisk_dup_dialog_test_',
    );
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
    xm8 = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    other = await model.addEmulator(
      name: 'Other',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('同じ ROM パスを登録しようとするとエラーを表示し、保存しない', (tester) async {
    final romPath = '${tempDir.path}/existing.m3u';
    await tester.runAsync(
      () => model.addGame(title: '既存', romPath: romPath, emulatorId: xm8.id),
    );

    await _pumpHost(
      tester,
      model,
      (context) => showGameDialog(context: context, model: model),
    );

    await tester.enterText(find.byKey(const Key('gameTitleField')), '重複');
    await tester.enterText(find.byKey(const Key('gameRomPathField')), romPath);
    await tester.tap(find.widgetWithText(MacButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('この ROM は「既存」として既に登録されています'), findsOneWidget);
    expect(find.text('ゲームを追加'), findsOneWidget);
    expect(model.games, hasLength(1));
  });

  testWidgets('編集時に自分自身の ROM パスは維持できる', (tester) async {
    final romPath = '${tempDir.path}/own.m3u';
    final game = await tester.runAsync(
      () => model.addGame(title: '自分', romPath: romPath, emulatorId: xm8.id),
    );

    await _pumpHost(
      tester,
      model,
      (context) =>
          showGameDialog(context: context, model: model, existingGame: game),
    );

    await tester.enterText(find.byKey(const Key('gameTitleField')), '自分2');
    await tester.tap(find.widgetWithText(MacButton, '保存'));
    // library.json の保存は実ファイル I/O。fake async のマイクロタスクを進める
    // pump と、実時間での待機を交互に行って完了させる。
    for (var i = 0; i < 5; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
    }
    await tester.pumpAndSettle();

    expect(model.games.single.title, '自分2');
    expect(find.text('ゲームを編集'), findsNothing);
  });

  testWidgets('編集時に他のゲームと重複する ROM パスへは変更できない', (tester) async {
    final existingPath = '${tempDir.path}/existing.m3u';
    final ownPath = '${tempDir.path}/own.m3u';
    await tester.runAsync(
      () =>
          model.addGame(title: '既存', romPath: existingPath, emulatorId: xm8.id),
    );
    final own = await tester.runAsync(
      () => model.addGame(title: '自分', romPath: ownPath, emulatorId: other.id),
    );

    await _pumpHost(
      tester,
      model,
      (context) =>
          showGameDialog(context: context, model: model, existingGame: own),
    );

    await tester.enterText(
      find.byKey(const Key('gameRomPathField')),
      existingPath,
    );
    await tester.tap(find.widgetWithText(MacButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('この ROM は「既存」として既に登録されています'), findsOneWidget);
    expect(model.games.firstWhere((g) => g.id == own!.id).romPath, ownPath);
  });
}
