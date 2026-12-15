import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/main.dart';
import 'package:flipdisk/models/app_theme.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late LibraryModel model;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_theme_test_');
    final paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Brightness brightnessOf(WidgetTester tester, Finder finder) =>
      CupertinoTheme.brightnessOf(tester.element(finder));

  testWidgets('既定のシステム設定に従うは OS の明暗に追従する', (tester) async {
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );

    await tester.pumpWidget(FlipDiskApp(model: model));
    await tester.pumpAndSettle();

    expect(model.themeMode, AppThemeMode.system);
    expect(
      brightnessOf(tester, find.textContaining('ドラッグ&ドロップ')),
      Brightness.dark,
    );
  });

  testWidgets('設定で外観をダーク / ライトに切り替えると即座に反映される', (tester) async {
    await tester.pumpWidget(FlipDiskApp(model: model));
    await tester.pumpAndSettle();

    // テスト環境の OS 設定はライト。
    expect(
      brightnessOf(tester, find.textContaining('ドラッグ&ドロップ')),
      Brightness.light,
    );

    await tester.tap(find.byIcon(CupertinoIcons.settings));
    await tester.pumpAndSettle();
    expect(find.text('システム設定に従う'), findsOneWidget);

    await tester.tap(find.text('システム設定に従う'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ダーク'));
    await tester.pumpAndSettle();

    expect(model.themeMode, AppThemeMode.dark);
    // ダイアログを開いたまま暗くなる。
    expect(brightnessOf(tester, find.text('設定')), Brightness.dark);

    await tester.tap(find.text('ダーク'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ライト'));
    await tester.pumpAndSettle();

    expect(model.themeMode, AppThemeMode.light);
    expect(brightnessOf(tester, find.text('設定')), Brightness.light);
  });
}
