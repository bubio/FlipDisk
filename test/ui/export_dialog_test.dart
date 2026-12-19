import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/dialogs/export_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

const _headerSize = 0x2B0;

Uint8List _buildBankHeader(List<int> nameBytes) {
  final header = Uint8List(_headerSize);
  for (var i = 0; i < nameBytes.length && i < 17; i++) {
    header[i] = nameBytes[i];
  }
  ByteData.sublistView(header).setUint32(0x1C, _headerSize, Endian.little);
  return header;
}

Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;
  late Game gameA;
  late Game gameB;
  late Game broken;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_export_dialog_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
    final emulator = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final d88Bytes = _buildBankHeader('SYSTEM'.codeUnits);

    Future<Game> add(String title, String path) async {
      await File(path).writeAsBytes(d88Bytes);
      return model.addGame(
        title: title,
        romPath: path,
        emulatorId: emulator.id,
      );
    }

    gameA = await add('Game A', '${tempDir.path}/a.d88');
    gameB = await add('Game B', '${tempDir.path}/b.d88');
    broken = await model.addGame(
      title: 'Broken',
      romPath: '${tempDir.path}/missing.d88',
      emulatorId: emulator.id,
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('選択済みゲームを書き出し、進捗後に結果を表示する', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final outputDir = Directory('${tempDir.path}/out');
    await tester.runAsync(() => outputDir.create());

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showExportDialog(
                  context: context,
                  model: model,
                  games: [gameA, gameB, broken],
                  destinationDirectory: outputDir.path,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();

    expect(find.text('ゲームをエクスポート'), findsOneWidget);

    await _waitFor(
      tester,
      () => find.textContaining('2 件を書き出しました').evaluate().isNotEmpty,
    );

    expect(find.text('2 件を書き出しました（1 件は失敗）'), findsOneWidget);
    expect(find.textContaining('Broken:'), findsOneWidget);
    expect(find.text('完了'), findsOneWidget);
    // broken はファイル作成対象外。残り 2 件が書き出される。
    final exportedA = await tester.runAsync(
      () => File('${outputDir.path}/Game A.zip').exists(),
    );
    final exportedB = await tester.runAsync(
      () => File('${outputDir.path}/Game B.zip').exists(),
    );
    final exportedBroken = await tester.runAsync(
      () => File('${outputDir.path}/Broken.zip').exists(),
    );
    expect(exportedA, isTrue);
    expect(exportedB, isTrue);
    expect(exportedBroken, isFalse);
  });
}
