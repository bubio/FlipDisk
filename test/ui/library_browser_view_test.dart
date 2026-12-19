import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flipdisk/library_model.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
import 'package:flipdisk/services/app_paths.dart';
import 'package:flipdisk/services/reveal.dart';
import 'package:flipdisk/ui/browser/game_list.dart';
import 'package:flipdisk/ui/browser/library_browser_view.dart';
import 'package:flipdisk/ui/browser/source_list.dart';
import 'package:flipdisk/ui/shelf/case_flow_view.dart';
import 'package:flipdisk/ui/shelf/game_case.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AppPaths paths;
  late LibraryModel model;
  late Game dragon;
  late Game snatcher;
  late Game ys;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('flipdisk_browser_test_');
    paths = AppPaths(tempDir);
    await paths.ensureDirectoriesExist();
    model = await LibraryModel.loadFrom(paths);

    final xm8 = await model.addEmulator(
      name: 'XM8',
      executable: '/bin/echo',
      arguments: '{rom}',
    );
    final m88m = await model.addEmulator(
      name: 'M88M',
      executable: '/bin/echo',
      arguments: '{rom}',
    );

    Future<Game> add(
      String title,
      String emulatorId, {
      int? year,
      String? publisher,
      String? genre,
    }) async {
      final romPath = '${tempDir.path}/$title.d88';
      await File(romPath).writeAsString('dummy');
      return model.addGame(
        title: title,
        romPath: romPath,
        emulatorId: emulatorId,
        releaseYear: year,
        publisher: publisher,
        genre: genre,
      );
    }

    dragon = await add(
      'Dragon Slayer',
      xm8.id,
      year: 1986,
      publisher: 'Falcom',
      genre: 'RPG',
    );
    snatcher = await add(
      'Snatcher',
      m88m.id,
      year: 1988,
      publisher: 'Konami',
      genre: 'ADV',
    );
    ys = await add('Ys', xm8.id, year: 1987, publisher: 'Falcom', genre: 'RPG');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> pumpBrowser(
    WidgetTester tester, {
    Size size = const Size(1200, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(CupertinoApp(home: _BrowserHarness(model: model)));
    await tester.pumpAndSettle();
  }

  Finder rowOf(Game game) => find.byKey(ValueKey('game-row-${game.id}'));

  testWidgets('3 部構成でソース一覧・フロー・一覧を表示する', (tester) async {
    await pumpBrowser(tester);

    expect(find.text('すべてのゲーム'), findsOneWidget);
    expect(find.text('XM8'), findsWidgets);
    expect(find.text('タイトル'), findsOneWidget);
    expect(find.text('発売年'), findsOneWidget);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('ソース一覧でエミュレータ別に絞り込める', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(find.text('M88M').first);
    await tester.pumpAndSettle();

    expect(find.text('Snatcher'), findsWidgets);
    expect(find.text('Dragon Slayer'), findsNothing);
    expect(find.textContaining('1 本中 1 本を選択'), findsOneWidget);
    expect(find.textContaining('M88M  ·  '), findsOneWidget);

    await tester.tap(find.text('すべてのゲーム'));
    await tester.pumpAndSettle();

    expect(find.text('Dragon Slayer'), findsWidgets);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('ツリーのジャンル・発売元で絞り込める', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(SourceListView),
        matching: find.text('ジャンル'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SourceListView),
        matching: find.text('RPG'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dragon Slayer'), findsWidgets);
    expect(find.text('Ys'), findsWidgets);
    expect(find.text('Snatcher'), findsNothing);
    expect(find.textContaining('ジャンル: RPG'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(SourceListView),
        matching: find.text('発売元'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SourceListView),
        matching: find.text('Konami'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Snatcher'), findsWidgets);
    expect(find.text('Dragon Slayer'), findsNothing);
    expect(find.textContaining('発売元: Konami'), findsOneWidget);
  });

  testWidgets('ソース一覧の右境界ドラッグで幅を変えられる', (tester) async {
    await pumpBrowser(tester);

    double sourceWidth() =>
        tester.getSize(find.byKey(const ValueKey('source-pane'))).width;
    final handle = find.byKey(const ValueKey('source-width-handle'));

    expect(sourceWidth(), 180);

    // tester.drag は最初の 20px をタッチスロップとして消費する。
    await tester.drag(handle, const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(sourceWidth(), 260);
    // ドラッグを離した時点で幅がモデル（＝library.json）へ渡る。
    expect(model.sourcePaneWidth, 260);

    // 最大はウィンドウ幅（1200px）の半分。
    await tester.drag(handle, const Offset(5000, 0));
    await tester.pumpAndSettle();
    expect(sourceWidth(), 600);

    // 最小は初期値と同じ 180px。
    await tester.drag(handle, const Offset(-5000, 0));
    await tester.pumpAndSettle();
    expect(sourceWidth(), 180);
    expect(model.sourcePaneWidth, 180);
  });

  testWidgets('保存済みのスプリット状態で開き、高さ比もドラッグで保存される', (tester) async {
    await tester.runAsync(() async {
      await model.setSourcePaneWidth(300);
      await model.setListFraction(0.6);
    });
    await pumpBrowser(tester);

    expect(
      tester.getSize(find.byKey(const ValueKey('source-pane'))).width,
      300,
    );
    final flowHeight = tester.getSize(find.byType(CaseFlowView)).height;
    final listHeight = tester.getSize(find.byType(GameListView)).height;
    // 境界のつまみ（8px）を含めた主ペインのうち 60% が一覧。
    expect(listHeight / (flowHeight + 8 + listHeight), closeTo(0.6, 0.001));

    await tester.drag(
      find.byKey(const ValueKey('list-height-handle')),
      const Offset(0, 100),
    );
    await tester.pumpAndSettle();

    expect(model.listFraction, lessThan(0.6));
    expect(model.listFraction, greaterThan(0));
  });

  testWidgets('一覧の行クリックで選択がフローと同期する', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(snatcher));
    await tester.pumpAndSettle();

    expect(model.selectedGameId, snatcher.id);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);

    await tester.tap(rowOf(ys));
    await tester.pumpAndSettle();

    expect(model.selectedGameId, ys.id);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('Cmd/Ctrl クリックで複数選択し、フローは最後のクリックに追従する', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(snatcher));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(rowOf(ys));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();

    expect(model.selectedGameIds, {snatcher.id, ys.id});
    expect(model.selectedGameId, ys.id);
    expect(find.text('3 本中 2 本を選択'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(CaseFlowView), matching: find.text('Ys')),
      findsWidgets,
    );

    // 選択中のアクティブ行をもう一度 Cmd クリックすると外れ、残りへ移る。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(rowOf(ys));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();

    expect(model.selectedGameIds, {snatcher.id});
    expect(model.selectedGameId, snatcher.id);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('Shift クリックで範囲選択し、Shift+矢印でも広げられる', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(dragon));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(rowOf(ys));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(model.selectedGameIds, {dragon.id, snatcher.id, ys.id});
    expect(model.selectedGameId, ys.id);
    expect(find.text('3 本中 3 本を選択'), findsOneWidget);

    await tester.tap(rowOf(dragon));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(model.selectedGameIds, {dragon.id, snatcher.id, ys.id});
    expect(model.selectedGameId, ys.id);
    expect(find.text('3 本中 3 本を選択'), findsOneWidget);
  });

  testWidgets('矢印キーの長押し（リピート）で選択が動き、Page Up/Down では選択が変わらない', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(dragon));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(model.selectedGameId, ys.id);

    // Page Up/Down は選択（カーソル）を動かさない。
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(model.selectedGameId, ys.id);
  });

  testWidgets('Cmd/Ctrl+A で表示中のゲームをすべて選択する', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(snatcher));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();

    expect(model.selectedGameIds, {dragon.id, snatcher.id, ys.id});
    expect(find.text('3 本中 3 本を選択'), findsOneWidget);
    expect(model.selectedGames.length, 3);
  });

  testWidgets('複数選択中の行の右クリックは選択を保ち、未選択行の右クリックは単一選択にする', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(snatcher));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(rowOf(ys));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(model.selectedGameIds, {snatcher.id, ys.id});

    await tester.tap(rowOf(ys), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(model.selectedGameIds, {snatcher.id, ys.id});
    expect(find.text('3 本中 2 本を選択'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.tap(rowOf(dragon), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(model.selectedGameIds, {dragon.id});
    expect(model.selectedGameId, dragon.id);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('フロー中央にタイトルとエミュレータ名を 2 行で表示する', (tester) async {
    await pumpBrowser(tester);
    await tester.tap(rowOf(snatcher));
    await tester.pumpAndSettle();

    final flow = find.byType(CaseFlowView);
    expect(
      find.descendant(of: flow, matching: find.text('Snatcher')),
      findsWidgets,
    );
    expect(
      find.descendant(of: flow, matching: find.text('M88M')),
      findsOneWidget,
    );
  });

  testWidgets('フローのドラッグでケースが追従して選択が移動する', (tester) async {
    await pumpBrowser(tester);
    final spacing =
        tester.getSize(find.byType(GameCaseWithSpine).first).width * 0.55;
    final center = tester.getCenter(find.byType(CaseFlowView));

    // 先頭で右へ引いても、先頭より前へは行かない。
    await tester.dragFrom(center, Offset(spacing * 2, 0));
    await tester.pumpAndSettle();
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);

    // 左へ 1.2 枚ぶん引くと 1 枚進み、最寄りのカードへ吸着する。
    await tester.dragFrom(center, Offset(-spacing * 1.2, 0));
    await tester.pumpAndSettle();
    expect(model.selectedGameId, snatcher.id);

    // 末尾を越えて引いても末尾で止まる。
    await tester.dragFrom(center, Offset(-spacing * 3, 0));
    await tester.pumpAndSettle();
    expect(model.selectedGameId, ys.id);
  });

  testWidgets('フローを速くフリックすると惰性で進む', (tester) async {
    await pumpBrowser(tester);
    final spacing =
        tester.getSize(find.byType(GameCaseWithSpine).first).width * 0.55;
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);

    // ほぼ動かさずに速く離す。ドラッグ量（0.5 枚）だけなら 1 枚目で止まるので、
    // 2 枚目以降へ進んでいれば惰性で流れたことになる。
    await tester.fling(
      find.byType(CaseFlowView),
      Offset(-spacing * 0.5, 0),
      3000,
    );
    await tester.pumpAndSettle();

    final index = model.games.indexWhere(
      (game) => game.id == model.selectedGameId,
    );
    expect(index, greaterThan(1));
  });

  testWidgets('右クリックメニューにファイルマネージャで開く項目がある', (tester) async {
    await pumpBrowser(tester);

    await tester.tap(rowOf(snatcher), buttons: kSecondaryButton);
    await tester.pumpAndSettle();

    expect(find.text('詳細'), findsOneWidget);
    expect(find.text(revealMenuLabel), findsOneWidget);
    expect(find.text('エクスポート...'), findsOneWidget);
    expect(find.text('編集'), findsOneWidget);
    expect(find.text('削除'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text(revealMenuLabel), findsNothing);
  });

  testWidgets('文字タイプで検索し Esc で解除する', (tester) async {
    await pumpBrowser(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pumpAndSettle();

    expect(find.text('Dragon Slayer'), findsWidgets);
    expect(find.text('Snatcher'), findsNothing);
    expect(find.text('1 本中 1 本を選択'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('Snatcher'), findsWidgets);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
  });

  testWidgets('Enter で選択ゲームを起動する', (tester) async {
    await pumpBrowser(tester);
    await tester.tap(rowOf(dragon));
    await tester.pumpAndSettle();
    expect(
      model.games.singleWhere((g) => g.id == dragon.id).lastPlayedAt,
      isNull,
    );

    // 起動は実ファイル・実プロセスを伴うため runAsync で実ゾーンに抜ける。
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(
      model.games.singleWhere((g) => g.id == dragon.id).lastPlayedAt,
      isNotNull,
    );
  });

  testWidgets('ヘッダクリックで昇順・降順を切り替えられる', (tester) async {
    await pumpBrowser(tester);
    expect(model.sortKey, GameSortKey.lastPlayed);
    expect(model.sortAscending, isFalse);

    await tester.tap(find.text('発売年'));
    await tester.pumpAndSettle();

    expect(model.sortKey, GameSortKey.releaseYear);
    expect(model.sortAscending, isTrue);
    expect(model.games.map((game) => game.title), [
      'Dragon Slayer',
      'Ys',
      'Snatcher',
    ]);

    await tester.tap(find.text('発売年'));
    await tester.pumpAndSettle();

    expect(model.sortAscending, isFalse);
    expect(model.games.map((game) => game.title), [
      'Snatcher',
      'Ys',
      'Dragon Slayer',
    ]);

    await tester.tap(find.text('タイトル'));
    await tester.pumpAndSettle();

    expect(model.sortKey, GameSortKey.title);
    expect(model.sortAscending, isTrue);
    expect(model.games.map((game) => game.title), [
      'Dragon Slayer',
      'Snatcher',
      'Ys',
    ]);
  });

  testWidgets('最小ウィンドウサイズではソース一覧を畳み、レイアウトが崩れない', (tester) async {
    await pumpBrowser(tester, size: const Size(720, 540));

    expect(tester.takeException(), isNull);
    expect(find.text('すべてのゲーム'), findsNothing);
    expect(find.text('3 本中 1 本を選択'), findsOneWidget);
    expect(find.text('タイトル'), findsOneWidget);

    await pumpBrowser(tester, size: const Size(900, 540));

    expect(tester.takeException(), isNull);
    expect(find.text('すべてのゲーム'), findsOneWidget);
  });
}

class _BrowserHarness extends StatefulWidget {
  const _BrowserHarness({required this.model});

  final LibraryModel model;

  @override
  State<_BrowserHarness> createState() => _BrowserHarnessState();
}

class _BrowserHarnessState extends State<_BrowserHarness> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) => CupertinoPageScaffold(
        child: LibraryBrowserView(
          model: widget.model,
          searchQuery: _query,
          onSearchChanged: (value) => setState(() => _query = value),
        ),
      ),
    );
  }
}
