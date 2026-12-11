import 'dart:io';

import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/ui/common/mac_controls.dart';
import 'package:flipdisk/ui/dialogs/emulator_manager_dialog.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// [label] を持つ [MacTextField] を [index] 番目まで探す（エミュレータ編集
/// ダイアログの paramDefs 編集表は MacTextField ベースのため）。
Finder _fieldWithLabel(String label, {int index = 0}) {
  return find
      .byWidgetPredicate((w) => w is MacTextField && w.label == label)
      .at(index);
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

  testWidgets('エミュレータ編集ダイアログ: 予約語キーは保存をブロックしエラー表示する', (tester) async {
    await _pumpHost(
      tester,
      model,
      (context) => showEmulatorManagerDialog(context: context, model: model),
    );

    await tester.tap(find.widgetWithText(MacButton, '追加'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('emulatorNameField')), 'XM8');
    await tester.enterText(
      find.byKey(const Key('emulatorExecutableField')),
      '/Applications/XM8.app',
    );
    await tester.enterText(
      find.byKey(const Key('emulatorArgumentsField')),
      '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
    );

    await tester.tap(find.widgetWithText(MacButton, 'パラメータを追加'));
    await tester.pumpAndSettle();

    await tester.enterText(_fieldWithLabel('キー'), 'rom');
    await tester.enterText(_fieldWithLabel('表示名'), 'ダメな例');

    await tester.tap(find.widgetWithText(MacButton, '保存'));
    await tester.pumpAndSettle();

    // ダイアログは閉じず、エラーメッセージが表示される。
    expect(find.byKey(const Key('emulatorNameField')), findsOneWidget);
    expect(find.textContaining('予約語'), findsOneWidget);
    expect(model.emulators, isEmpty);
  });

  testWidgets('エミュレータ編集ダイアログ: XM8 の標準登録例(仕様書 §8.1)を paramDefs 付きで登録できる', (
    tester,
  ) async {
    await _pumpHost(
      tester,
      model,
      (context) => showEmulatorManagerDialog(context: context, model: model),
    );

    await tester.tap(find.widgetWithText(MacButton, '追加'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('emulatorNameField')), 'XM8');
    await tester.enterText(
      find.byKey(const Key('emulatorExecutableField')),
      '/Applications/XM8.app',
    );
    await tester.enterText(
      find.byKey(const Key('emulatorArgumentsField')),
      '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
    );

    // 4 行追加: system(choice) / clock(choice) / bank1(bank) / bank2(bank)。
    for (var i = 0; i < 4; i++) {
      final addButton = find.widgetWithText(MacButton, 'パラメータを追加');
      await tester.ensureVisible(addButton);
      await tester.pumpAndSettle();
      await tester.tap(addButton);
      await tester.pumpAndSettle();
    }

    Future<void> setType(int rowIndex, ParamType type) async {
      final dropdown = find
          .byWidgetPredicate((w) => w is MacPopupButton<ParamType>)
          .at(rowIndex);
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(type.name).last);
      await tester.pumpAndSettle();
    }

    await tester.enterText(_fieldWithLabel('キー', index: 0), 'system');
    await tester.enterText(_fieldWithLabel('表示名', index: 0), 'BASIC モード');
    await setType(0, ParamType.choice);
    await tester.enterText(
      _fieldWithLabel('選択肢(|区切り)', index: 0),
      'V1S|V1H|V2|N',
    );
    await tester.enterText(_fieldWithLabel('既定値', index: 0), 'V2');

    await tester.enterText(_fieldWithLabel('キー', index: 1), 'clock');
    await tester.enterText(_fieldWithLabel('表示名', index: 1), 'クロック');
    await setType(1, ParamType.choice);
    await tester.enterText(_fieldWithLabel('選択肢(|区切り)', index: 1), '4|8|8H');
    await tester.enterText(_fieldWithLabel('既定値', index: 1), '4');

    await tester.enterText(_fieldWithLabel('キー', index: 2), 'bank1');
    await tester.enterText(_fieldWithLabel('表示名', index: 2), 'ドライブ1');
    await setType(2, ParamType.bank);

    await tester.enterText(_fieldWithLabel('キー', index: 3), 'bank2');
    await tester.enterText(_fieldWithLabel('表示名', index: 3), 'ドライブ2');
    await setType(3, ParamType.bank);

    final saveButton = find.widgetWithText(MacButton, '保存');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(model.emulators, hasLength(1));
    final xm8 = model.emulators.single;
    expect(xm8.name, 'XM8');
    expect(xm8.paramDefs.map((d) => d.key), [
      'system',
      'clock',
      'bank1',
      'bank2',
    ]);
    expect(xm8.paramDefs[0].type, ParamType.choice);
    expect(xm8.paramDefs[0].choices, ['V1S', 'V1H', 'V2', 'N']);
    expect(xm8.paramDefs[0].defaultValue, 'V2');
    expect(xm8.paramDefs[1].defaultValue, '4');
    expect(xm8.paramDefs[2].type, ParamType.bank);
    expect(xm8.paramDefs[3].type, ParamType.bank);
  });
}
