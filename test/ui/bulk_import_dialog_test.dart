import 'dart:io';
import 'dart:typed_data';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/dialogs/bulk_import_dialog.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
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
  // ダイアログ表示直後はスキャン中の CupertinoActivityIndicator（indeterminate）が
  // 出るため、アニメーションが止まるのを待つ pumpAndSettle は使えない。
  await tester.pump();
}

/// widget 内部の real I/O（フォルダ走査・D88 解析・保存）は FakeAsync ゾーン上で
/// 完了通知がキューされるため、実時間を挟みつつ pump() してフラッシュされるのを
/// 待つ（test/ui/game_dialog_param_test.dart と同じパターン）。
Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  // フルスイート実行時は他ファイルの flutter_tester プロセスと CPU を奪い合うため、
  // 単体実行より余裕を持った上限にする（40 回=2秒だと並列実行時に稀に間に合わない）。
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

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'flipdisk_bulk_import_dialog_test_',
    );
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('フォルダ一括取込ダイアログ: 検出 → プレビュー → 取込実行で登録件数と bank 自動判定が仕様通りになる', (
    tester,
  ) async {
    final importRoot = Directory('${tempDir.path}/import_root');
    await tester.runAsync(() => importRoot.create(recursive: true));

    final xm8 = (await tester.runAsync(
      () => model.addEmulator(
        name: 'XM8',
        executable: '/Applications/XM8.app',
        arguments: '--system {system} {rom}#{bank1} {rom}#{bank2}',
        paramDefs: [
          ParamDef(
            key: 'system',
            label: 'BASIC モード',
            type: ParamType.choice,
            choices: const ['V1S', 'V2'],
            defaultValue: 'V2',
          ),
          ParamDef(key: 'bank1', label: 'ドライブ1', type: ParamType.bank),
          ParamDef(key: 'bank2', label: 'ドライブ2', type: ParamType.bank),
        ],
      ),
    ))!;

    // 単独フォルダ（2 バンク D88）→ タイトルはフォルダ名、bank1=0/bank2=1 が自動設定される。
    final single = Directory('${importRoot.path}/アークス２');
    await tester.runAsync(() => single.create(recursive: true));
    final d88Bytes = _concatBanks([
      _buildBankHeader('SYSTEM'.codeUnits),
      _buildBankHeader('MAP'.codeUnits),
    ]);
    await tester.runAsync(
      () => File('${single.path}/アークス２.d88').writeAsBytes(d88Bytes),
    );

    // 複数 ROM フォルダ → タイトルは各ファイル名。
    final multi = Directory('${importRoot.path}/あ');
    await tester.runAsync(() => multi.create(recursive: true));
    await tester.runAsync(
      () => File('${multi.path}/ゲームA.d88').writeAsBytes(d88Bytes),
    );
    await tester.runAsync(
      () => File('${multi.path}/ゲームB.d88').writeAsBytes(d88Bytes),
    );

    await _pumpHost(
      tester,
      (context) => showBulkImportDialog(
        context: context,
        model: model,
        folderPath: importRoot.path,
      ),
    );

    await _waitFor(tester, () => find.text('検出件数: 3 件').evaluate().isNotEmpty);
    expect(find.text('検出件数: 3 件'), findsOneWidget);
    expect(find.text('アークス２'), findsOneWidget);
    expect(find.text('ゲームA'), findsOneWidget);
    expect(find.text('ゲームB'), findsOneWidget);

    await tester.tap(find.widgetWithText(MacButton, '取込実行'));
    await tester.pump();

    await _waitFor(
      tester,
      () => find.textContaining('登録').evaluate().isNotEmpty,
    );
    expect(find.text('登録 3 件 / スキップ 0 件'), findsOneWidget);

    expect(model.games, hasLength(3));
    final arcus = model.games.firstWhere((g) => g.title == 'アークス２');
    expect(arcus.params['bank1'], '0');
    expect(arcus.params['bank2'], '1');
    expect(arcus.emulatorId, xm8.id);

    // 同じフォルダを再度取込むと全件スキップされ、保存は増えない。
    await tester.tap(find.widgetWithText(MacButton, '閉じる'));
    await tester.pumpAndSettle();

    await _pumpHost(
      tester,
      (context) => showBulkImportDialog(
        context: context,
        model: model,
        folderPath: importRoot.path,
      ),
    );
    await _waitFor(tester, () => find.text('検出件数: 3 件').evaluate().isNotEmpty);
    await tester.tap(find.widgetWithText(MacButton, '取込実行'));
    await tester.pump();
    await _waitFor(
      tester,
      () => find.textContaining('登録').evaluate().isNotEmpty,
    );
    expect(find.text('登録 0 件 / スキップ 3 件'), findsOneWidget);
    expect(model.games, hasLength(3));
  });
}
