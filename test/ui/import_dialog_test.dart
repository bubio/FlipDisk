import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/main.dart';
import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/zip_writer.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
import 'package:flipdisk/ui/dialogs/import_dialog.dart';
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

Uint8List _concatBanks(List<Uint8List> banks) {
  final total = banks.fold<int>(0, (sum, b) => sum + b.length);
  final result = Uint8List(total);
  var offset = 0;
  for (final b in banks) {
    result.setRange(offset, offset + b.length, b);
    offset += b.length;
  }
  return result;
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
  late Emulator xm8;
  late Emulator other;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_import_dialog_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
    xm8 = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '--system {system} {rom}#{bank1}',
      paramDefs: [
        ParamDef(
          key: 'system',
          label: 'BASIC',
          type: ParamType.choice,
          choices: const ['V1S', 'V1H', 'V2', 'N'],
          defaultValue: 'V2',
        ),
        ParamDef(
          key: 'clock',
          label: 'Clock',
          type: ParamType.choice,
          choices: const ['4', '8'],
          defaultValue: '4',
        ),
        ParamDef(
          key: 'extram',
          label: 'Extram',
          type: ParamType.choice,
          choices: const ['0', '1', '8'],
          defaultValue: '0',
        ),
        ParamDef(key: 'bank1', label: 'Drive 1', type: ParamType.bank),
      ],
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

  testWidgets('パッケージをインポートし、メタデータ・カバー・起動パラメータを登録する', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final d88Bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('MAP'.codeUnits),
    ]);
    final coverBytes = Uint8List.fromList([5, 4, 3, 2, 1]);
    final goodPackage = File('${tempDir.path}/good.zip');
    await tester.runAsync(
      () => goodPackage.writeAsBytes(
        buildZip([
          ZipEntryData(
            name: 'meta.toml',
            bytes: Uint8List.fromList(
              utf8.encode(
                'schemaVersion = 1\n'
                'title = "Imported Game"\n'
                'maker = "Imported Maker"\n'
                'releaseYear = 1988\n'
                'releaseMonth = 11\n'
                'genre = "Action"\n'
                'description = "Imported overview"\n'
                'lastPlayedAt = "2026-12-19T06:57:03.000Z"\n'
                'cover = "cover.png"\n'
                '\n'
                '[machine]\n'
                'boot = "n88-v1s"\n'
                'clock = 8\n'
                'extram = 1\n',
              ),
            ),
          ),
          ZipEntryData(name: 'cover.png', bytes: coverBytes),
          ZipEntryData(name: 'Original Name.d88', bytes: d88Bytes),
        ]),
      ),
    );
    final badPackage = File('${tempDir.path}/bad.zip');
    await tester.runAsync(
      () => badPackage.writeAsBytes(
        buildZip([
          ZipEntryData(name: 'game.7z', bytes: Uint8List.fromList([1, 2, 3])),
        ]),
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showImportDialog(
                  context: context,
                  model: model,
                  packagePaths: [goodPackage.path, badPackage.path],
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

    expect(find.text('ゲームをインポート'), findsOneWidget);
    expect(find.text('2 件のパッケージ'), findsOneWidget);
    expect(find.text('good.zip'), findsOneWidget);
    expect(find.text('bad.zip'), findsOneWidget);

    // 既定では先頭のエミュレータが選ばれている。
    expect(find.text('XM8'), findsOneWidget);

    await tester.tap(find.text('XM8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.text('XM8'), findsNothing);
    expect(find.text('Other'), findsOneWidget);

    await tester.tap(find.widgetWithText(MacButton, 'インポート'));
    await tester.pump();

    await _waitFor(
      tester,
      () => find.textContaining('1 件をインポートしました').evaluate().isNotEmpty,
    );

    expect(find.text('1 件をインポートしました（1 件は失敗）'), findsOneWidget);
    expect(find.text('bad.zip: meta.toml が見つかりません'), findsOneWidget);
    expect(model.games, hasLength(1));
    final game = model.games.single;
    expect(game.title, 'Imported Game');
    expect(game.publisher, 'Imported Maker');
    expect(game.genre, 'Action');
    expect(game.releaseYear, 1988);
    expect(game.releaseMonth, 11);
    expect(game.overview, 'Imported overview');
    expect(game.lastPlayedAt?.toUtc(), DateTime.utc(2026, 12, 19, 6, 57, 3));
    expect(game.emulatorId, other.id);
    expect(game.params, isEmpty);
    // ゲーム本体は選択した ZIP ファイルそのものを登録する。
    expect(game.romPath, goodPackage.path);
    expect(await tester.runAsync(() => goodPackage.exists()), isTrue);
    expect(game.coverImage, endsWith('.png'));
    expect(
      await tester.runAsync(
        () => File('${paths.coversDir.path}/${game.coverImage}').readAsBytes(),
      ),
      coverBytes,
    );

    await tester.tap(find.widgetWithText(MacButton, '完了'));
    await tester.pumpAndSettle();
    expect(find.text('ゲームをインポート'), findsNothing);
  });

  testWidgets('選択したエミュレータの宣言に合わせて起動パラメータを設定する', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final packageFile = File('${tempDir.path}/game.zip');
    await tester.runAsync(
      () => packageFile.writeAsBytes(
        buildZip([
          ZipEntryData(
            name: 'meta.toml',
            bytes: Uint8List.fromList(
              utf8.encode(
                'schemaVersion = 1\n'
                'title = "Params Game"\n'
                '\n'
                '[machine]\n'
                'boot = "n88-v1s"\n'
                'clock = 8\n'
                'extram = 1\n',
              ),
            ),
          ),
          ZipEntryData(
            name: 'disk.d88',
            bytes: _concatBanks([
              _buildBankHeader('SYSTEM'.codeUnits),
              _buildBankHeader('MAP'.codeUnits),
            ]),
          ),
        ]),
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showImportDialog(
                  context: context,
                  model: model,
                  packagePaths: [packageFile.path],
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

    // 先頭の XM8 を選んだまま実行する。
    await tester.tap(find.widgetWithText(MacButton, 'インポート'));
    await tester.pump();

    await _waitFor(
      tester,
      () => find.textContaining('1 件をインポートしました').evaluate().isNotEmpty,
    );

    expect(find.text('1 件をインポートしました'), findsOneWidget);
    final game = model.games.single;
    expect(game.emulatorId, xm8.id);
    expect(game.lastPlayedAt, isNull);
    expect(game.params, {
      'system': 'V1S',
      'clock': '8',
      'extram': '1',
      'bank1': '0',
    });
  });

  testWidgets('既に登録されているパッケージは失敗として表示し、重複登録しない', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final packageFile = File('${tempDir.path}/already.zip');
    await tester.runAsync(() => packageFile.writeAsBytes([1, 2, 3]));
    await tester.runAsync(
      () => model.addGame(
        title: '既登録',
        romPath: packageFile.path,
        emulatorId: other.id,
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showImportDialog(
                  context: context,
                  model: model,
                  packagePaths: [packageFile.path],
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

    await tester.tap(find.widgetWithText(MacButton, 'インポート'));
    await tester.pump();

    await _waitFor(
      tester,
      () => find.textContaining('0 件をインポートしました').evaluate().isNotEmpty,
    );

    expect(find.text('0 件をインポートしました（1 件は失敗）'), findsOneWidget);
    expect(find.text('already.zip: 既に登録されています'), findsOneWidget);
    expect(model.games, hasLength(1));
    expect(model.games.single.title, '既登録');
  });

  testWidgets('エミュレータが未登録の場合はインポートできない', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final emptyTemp = await tester.runAsync(
      () => Directory.systemTemp.createTemp('flipdisk_import_empty_'),
    );
    addTearDown(() async {
      if (await emptyTemp!.exists()) await emptyTemp.delete(recursive: true);
    });
    final emptyPaths = AppPaths(emptyTemp!);
    await tester.runAsync(emptyPaths.ensureDirectoriesExist);
    final emptyModel = await tester.runAsync(
      () => LibraryModel.loadFrom(emptyPaths),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => showImportDialog(
                  context: context,
                  model: emptyModel!,
                  packagePaths: ['${emptyTemp.path}/x.zip'],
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

    expect(find.text('エミュレータが登録されていません。設定から追加してください。'), findsOneWidget);
    final importButton = tester.widget<MacButton>(
      find.widgetWithText(MacButton, 'インポート'),
    );
    expect(importButton.onPressed, isNull);
  });

  testWidgets('メイン画面のツールバーにインポートボタンがある', (tester) async {
    // FlipDiskApp は MainFlutterWindow 由来の初期化を行わずに描画できる。
    await tester.pumpWidget(FlipDiskApp(model: model));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('インポート'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.square_arrow_down), findsOneWidget);
  });
}
