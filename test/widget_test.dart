import 'dart:io';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/main.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ライブラリが空なら ROM の登録を促す', (tester) async {
    final environment = await tester.runAsync(() async {
      final tempDir = await Directory.systemTemp.createTemp(
        'flipdisk_main_test_',
      );
      final paths = AppPaths(tempDir);
      await paths.ensureDirectoriesExist();
      final model = await LibraryModel.loadFrom(paths);
      return (tempDir: tempDir, model: model);
    });
    final tempDir = environment!.tempDir;
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    await tester.pumpWidget(FlipDiskApp(model: environment.model));
    await tester.pumpAndSettle();

    expect(find.textContaining('ドラッグ&ドロップ'), findsOneWidget);
  });
}
