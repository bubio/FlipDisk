import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/i18n/app_strings.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/main.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_language_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  testWidgets('設定で言語を英語に切り替えると文言が変わり、保存される', (tester) async {
    await tester.pumpWidget(FlipDiskApp(model: model));
    await tester.pumpAndSettle();

    // 既定は日本語。
    expect(model.language, AppLanguage.ja);
    expect(find.textContaining('ドラッグ&ドロップ'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.settings));
    await tester.pumpAndSettle();
    expect(find.text('設定'), findsOneWidget);

    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(model.language, AppLanguage.en);

    // ダイアログを開いたまま、文言が英語へ切り替わる。
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Emulator Manager'), findsOneWidget);
    expect(find.text('Sound Effects'), findsOneWidget);
    expect(model.language, AppLanguage.en);

    await tester.tap(find.widgetWithText(MacButton, 'Close'));
    await tester.pumpAndSettle();
    expect(
      find.text('Drag and drop ROM files or game packages here to add games'),
      findsOneWidget,
    );
  });

  testWidgets('英語設定ではソース一覧・一覧ヘッダ・ステータスも英語になる', (tester) async {
    await tester.runAsync(() async {
      final emulator = await model.addEmulator(
        name: 'XM8',
        executable: '/bin/echo',
        arguments: '{rom}',
      );
      final romPath = '${tempDir.path}/Ys.d88';
      await File(romPath).writeAsString('dummy');
      await model.addGame(
        title: 'Ys',
        romPath: romPath,
        emulatorId: emulator.id,
      );
      await model.setLanguage(AppLanguage.en);
    });

    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FlipDiskApp(model: model));
    await tester.pumpAndSettle();

    expect(find.text('All Games'), findsOneWidget);
    expect(find.text('Emulators'), findsOneWidget);
    expect(find.text('Title'), findsWidgets);
    expect(find.text('1 of 1 selected'), findsOneWidget);
  });
}
