import 'dart:io';
import 'dart:typed_data';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/placeholder.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
import 'package:flipdisk/ui/dialogs/game_dialog.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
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

Future<void> _pumpHost(
  WidgetTester tester,
  LibraryModel model,
  void Function(BuildContext) openDialog,
) async {
  // 実際のデスクトップウィンドウに近いサイズを与え、ダイアログ内の要素が
  // テスト用ビューポート外に出て tap できなくなるのを防ぐ。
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

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_dialog_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'ゲーム登録ダイアログ: 2 バンク D88 で bank1=0/bank2=1 が自動選択され、展開結果が仕様書 §8.1 と一致する',
    (tester) async {
      // testWidgets は FakeAsync ゾーン上で動くため、実 I/O を伴う直接 await は
      // tester.runAsync() で実ゾーンに抜けて実行する必要がある。
      final xm8 = (await tester.runAsync(
        () => model.addEmulator(
          name: 'XM8',
          executable: '/Applications/XM8.app',
          arguments:
              '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
          paramDefs: [
            ParamDef(
              key: 'system',
              label: 'BASIC モード',
              type: ParamType.choice,
              choices: const ['V1S', 'V1H', 'V2', 'N'],
              defaultValue: 'V2',
            ),
            ParamDef(
              key: 'clock',
              label: 'クロック',
              type: ParamType.choice,
              choices: const ['4', '8', '8H'],
              defaultValue: '4',
            ),
            ParamDef(key: 'bank1', label: 'ドライブ1', type: ParamType.bank),
            ParamDef(key: 'bank2', label: 'ドライブ2', type: ParamType.bank),
          ],
        ),
      ))!;

      final d88Bytes = _concatBanks([
        _buildBankHeader('SYSTEM'.codeUnits),
        _buildBankHeader('MAP'.codeUnits),
      ]);
      final romFile = File('${tempDir.path}/Ａ列車で行こう.d88');
      await tester.runAsync(() => romFile.writeAsBytes(d88Bytes));

      await _pumpHost(
        tester,
        model,
        (context) => showGameDialog(context: context, model: model),
      );

      await tester.enterText(
        find.byKey(const Key('gameTitleField')),
        'Ａ列車で行こう',
      );
      await tester.enterText(
        find.byKey(const Key('gameRomPathField')),
        romFile.path,
      );
      // ROM Path の onChanged が発火する D88 解析は実 I/O。完了通知は
      // FakeAsync ゾーンにキューされるため、実時間を挟みつつ何度も
      // pump() してフラッシュされるのを待つ。
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.text('0: SYSTEM').evaluate().isNotEmpty) break;
      }

      // bank1 / bank2 のドロップダウンにバンク名が出て、0 / 1 が選択されている。
      expect(find.text('0: SYSTEM'), findsOneWidget);
      expect(find.text('1: MAP'), findsOneWidget);

      await tester.tap(find.widgetWithText(MacButton, '保存'));
      await tester.pumpAndSettle();

      expect(model.games, hasLength(1));
      final game = model.games.single;
      expect(game.params['system'], 'V2');
      expect(game.params['clock'], '4');
      expect(game.params['bank1'], '0');
      expect(game.params['bank2'], '1');

      final args = await tester.runAsync(
        () => expandArguments(
          arguments: xm8.arguments,
          game: game,
          paths: paths,
          paramDefs: xm8.paramDefs,
        ),
      );
      final romAbsolute = File(romFile.path).absolute.path;
      expect(args, [
        '--system',
        'V2',
        '--clock',
        '4',
        '$romAbsolute#0',
        '$romAbsolute#1',
      ]);
    },
  );
}
