# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## プロジェクトの現状

**開発計画書の Phase 0〜13 は実装済み**（v3: ゲーム別起動パラメータ / D88 バンク自動判定 /
フォルダ一括取込 / XM8 実機起動確認）。機能追加・変更を行う際も、まず仕様書の
スコープ制約（下記「実装しないもの」）に反していないかを確認すること。

必読ドキュメント（優先順）:

1. `docs/dev/FlipDisk_Specification_v3.md` — **仕様の正**。全機能・全決定事項（v2 との差分は同書 §10）
2. `docs/dev/FlipDisk_Development_Plan_v2.md` — 実装手順（Phase 8〜13、v3 対応）。実装はこの計画書に従うこと
   （Phase 0〜7 の記録は `FlipDisk_Development_Plan_v1.md`）
3. `docs/dev/FlipDisk_Development_Concept_v1.md` — 背景・思想

`docs/dev` は `git@github.com:bubio/dev-docs.git` の `flipdisk` ブランチを
サブモジュールとして取り込んでいる。仕様書・計画書を編集したら `docs/dev` 内で
コミット・プッシュし、親リポジトリでサブモジュールの参照を更新してコミットする。

## 開発コマンド（fvm 必須）

この環境の Flutter は **fvm 管理**であり、プロジェクトには **3.50.2** が固定されている（`.fvmrc`）。
`flutter` / `dart` を直接呼ばず、**必ず `fvm flutter` / `fvm dart` を使うこと**
（`flutter` は対話シェルの alias、`dart` は PATH に存在しないため直接呼ぶと失敗する）。

```bash
fvm flutter run -d macos          # アプリ実行
fvm flutter test                  # 全テスト
fvm flutter test test/services/placeholder_test.dart   # 単一テストファイル
fvm flutter analyze               # 静的解析（警告ゼロを維持）
fvm dart format .                 # フォーマット（.dart 編集時はフックが自動実行）
fvm flutter build macos           # リリースビルド
```

ハーネス構成（`.claude/settings.json` / `.mcp.json`）:

- `.dart` 編集時に `fvm dart format` が自動適用される（PostToolUse フック）
- 素の `flutter` / `dart` コマンドはフックが自動ブロックする
- **Dart MCP サーバー**（`mcp__dart__*`）が使える: analyze / dart fix / ホットリロード / widget inspector / ランタイムエラー取得 / テスト実行。アプリの起動確認やデバッグは Bash より MCP ツールを優先する

## FlipDisk とは

レトロゲーム用の**ゲームライブラリ兼ランチャー**。OpenEmu や Playnite のような統合環境は目指さず、「ゲームを選び、適切なエミュレータで起動する」ことだけに徹する。当面は **Bubilator** の関連ツールとして開発する。

アプリの主役はエミュレータではなく「**ゲームを選ぶ体験**」。一覧クリックではなく、パッケージを少し重ねて表示し、左右キー/ホイールで「パタッ」とケースをめくる感覚の UI を目指す（アプリ名 = Disk を選ぶ + ケースを Flip）。優先順位は 1. 自分が毎日使いたくなる 2. シンプル 3. 起動が速い 4. UI の楽しさ。

## 設計上の最重要制約 — 「実装しないもの」

このプロジェクトの本質はスコープの厳格な絞り込みにある。**以下は第一段階では実装しない。機能追加を提案・実装する前に、この制約に反していないか必ず確認すること。**

- プラグイン / クラウド同期 / ストア連携
- エミュレータ制御 API（エミュレータとの API 連携は一切行わない）
- コントローラー管理 / エミュレータ設定管理

第一段階の必須機能は「ゲームライブラリ、パッケージ画像表示、タイトル検索、最近遊んだゲーム、ダブルクリックで起動」に、v3 で「フォルダ一括取込」「ゲーム別起動パラメータ（D88 バンク自動判定含む）」を加えたもの。タグ・お気に入り・プレイ時間・メモ・スクリーンショット・RetroAchievements・起動履歴などは「必要になってから」追加する将来案件であり、先回りして実装しない（複数の物理ファイルにまたがるディスクセット管理は将来候補のまま。単一 D88 内の複数ディスクは bank 型パラメータで第一段階の範囲）。

## データモデル（v3）

意図的に最小限に保つ。フィールドを増やす前に本当に必要か問うこと。

- **Emulator**: Name / Executable / Arguments / `paramDefs`（ゲーム別起動パラメータの定義。
  `key` / `label` / `type`（choice・text・bank）/ `choices` / `defaultValue`）
- **Game**: Title / ROM Path / Cover Image / Emulator / `params`（`paramDefs` の key に対する値）

## エミュレータ連携（CLI 前提）

各エミュレータは「実行ファイル」と「引数」だけで設定でき、CLI 起動を前提とする。API 連携はしない。

引数は**プレースホルダー方式**で将来のエミュレータ（M88M, XM8, BubiBoy, X88000M 等）へ対応する:

- 組み込み 5 種: `{rom}` / `{rom_dir}` / `{rom_name}` / `{save_dir}` / `{working_dir}`
- エミュレータが `paramDefs` で宣言した任意のキー（例: `{system}` `{bank1}`）。値は
  ゲームごとの `params`、無ければ `ParamDef.defaultValue` から展開される。トークン内の
  いずれかのプレースホルダーが空文字列に展開された場合、そのトークンは省略される
  （仕様書 §7.3）

例: `Executable: /Applications/XM8.app`, `Arguments: --system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}`
（実運用の登録例は仕様書 §8.1 / README を参照）。組み込みプレースホルダーはこれ以上は必要になってから追加する。

## 技術スタック（確定）

- **Flutter 3.50.2（fvm 固定）/ Dart 3.14**。対象: macOS (Intel/Apple silicon), Windows (x64/arm64), Linux (x64/arm64)
- UI は **Cupertino ベース**（`cupertino_ui`）。macOS 風の見た目を全 OS 共通で使う（Platform 分岐しない）。
  macOS のみ、タイトルバーを透過して Flutter 側のツールバーと一体化する（`MainFlutterWindow.swift`）
- 依存パッケージは開発計画書 §1.2 の 5 つ + Flutter 公式パッケージ 2 つ + `window_manager` のみ（path_provider / uuid / desktop_drop / file_selector / audioplayers / cupertino_ui / cupertino_icons / window_manager）。`cupertino_ui` は Flutter 3.50 で `package:flutter/cupertino.dart` の代替となる公式分割パッケージ、`cupertino_icons` は同アイコンフォント、`window_manager` はウィンドウの位置・大きさ・最大化状態の保存・復元（v3.11、ユーザー承認済み）に使う。**これ以上は勝手に追加しない**
- 状態管理は `ChangeNotifier` + `ListenableBuilder` のみ。状態管理パッケージは使わない
- ディレクトリ構成・フェーズ順序は開発計画書 §1.4 / §2 に固定されている

## アーキテクチャ概要

- `lib/models/`: `Emulator` / `Game` / `LibraryData` / `ParamDef` / `WindowState`。フィールドと
  `toJson`/`fromJson` のみを持つデータクラス。ロジックは持たない
- `lib/services/`: I/O とロジック層。`app_paths.dart`（保存先パス解決）/
  `library_store.dart`（JSON の原子的読み書き）/ `placeholder.dart`（起動引数のプレース
  ホルダー展開 + `paramDefs`/`params` の展開・検証）/ `launcher.dart`（プロセス起動）/
  `search.dart`（検索の正規化・ソート比較）/ `d88.dart`（D88 ヘッダ解析でバンク数・バンク名を
  取得。ヘッダのみ読みファイル全体は読まない）/ `bulk_import.dart`（フォルダ一括取込の
  ファイル列挙・タイトル決定）/ `window_state.dart`（起動時のウィンドウ復元と、
  移動・リサイズ・最大化の監視・間引き保存）
- `lib/library_model.dart`: 唯一の `ChangeNotifier`。UI から呼ばれる全ての操作
  （追加・更新・削除・起動・並び替え・一括追加 `addGames`、スプリット状態の保存等）は
  ここを経由し、変更のたびに `library_store` へ即時保存する（`addGames` は一括分をまとめて
  1 回だけ保存する。ウィンドウ状態だけはイベントが連続するためメモリ更新＋間引き保存）
- `lib/ui/`: `common/`（macOS 風の共通部品 `mac_controls.dart` / `mac_dialog.dart` /
  `mac_menu.dart`）/ `browser/`（メイン画面。`library_browser_view.dart` がソース一覧・
  Cover Flow・ゲーム一覧の 3 部構成と検索 / 選択同期を持ち、`source_list.dart` /
  `game_list.dart` が各部分）/ `shelf/`（Cover Flow 本体 `case_flow_view.dart` と
  ケース描画）/ `detail/`（ゲーム詳細画面。フローの中央カードをクリックすると開き、
  Hero でカバーが繋がる）/ `dialogs/`（ゲーム・エミュレータの登録編集
  ＝ `paramDefs`/params 編集含む、フォルダ一括取込、エラー表示）/ `settings/`（設定ダイアログ）。
  すべて `LibraryModel` を受け取って表示するだけで、状態は持たせない
  （`LibraryBrowserView` の検索・ソース選択、`CaseFlowView` のアニメーション、
  `GameDetailView` のフォーカス等の一時状態を除く。スプリットの幅・高さ比は
  `LibraryModel` 経由で `library.json` に保存する）
- 永続化ファイルの場所（macOS の例。`path_provider` の `getApplicationSupportDirectory()` 基点）:
  `~/Library/Application Support/com.bubio.flipdisk/library.json`（+ `covers/` / `saves/`）
