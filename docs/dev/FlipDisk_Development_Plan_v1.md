# FlipDisk 開発計画書 v1

本書は FlipDisk 第一段階の実装手順を定める開発計画書である。
実装者はこの計画書の順序・決定事項に従うこと。

---

## 0. 実装者への指示（最初に読むこと）

### 0.1 参照ドキュメント

| ドキュメント | 役割 |
|---|---|
| `docs/dev/FlipDisk_Specification_v2.md` | **仕様の正**。何を作るかはすべてここに従う |
| `docs/dev/FlipDisk_Development_Concept_v1.md` | 背景・思想の理解用 |
| 本書 | どの順番で・どう作り・どう確認するか |

ドキュメント間に矛盾がある場合は **Specification v2 を正** とする。
本書と仕様書が矛盾する場合も仕様書を優先し、矛盾を発見したらユーザーに報告する。

### 0.2 実装の鉄則

1. **仕様外の機能を追加しない。** 仕様書 §3.2（実装しないもの）と §3.3（将来候補）に
   挙げられたものは、たとえ実装が容易でも作らない。「あると便利」は禁止。
2. **データモデルにフィールドを追加しない。** 仕様書 §6 の定義がすべて。
3. **依存パッケージを勝手に追加しない。** 本書 §1.2 のリストがすべて。
   どうしても必要な場合は追加前にユーザーに確認する。
4. **各フェーズの完了条件を検証してから次のフェーズへ進む。** 検証結果
   （テスト出力・動作確認の内容）をユーザーに報告する。
5. 迷ったら「よりシンプルな方」を選ぶ。それでも迷ったらユーザーに聞く。

---

## 1. 技術スタック詳細

### 1.1 基盤

| 項目 | 決定 |
|---|---|
| フレームワーク | Flutter **3.44.4**（fvm でプロジェクト固定済み: `.fvmrc`）/ Dart 3.12 |
| コマンド実行 | **必ず `fvm flutter` / `fvm dart` を使う**。素の `flutter` / `dart` は非対話シェルでは使えない |
| 対象プラットフォーム | `macos`, `windows`, `linux`（`fvm flutter create --platforms=macos,windows,linux`） |
| 開発・動作確認環境 | macOS（このマシン）。他 OS はビルド可能な構成を保つのみで確認不要 |
| ハーネス設定 | `.claude/settings.json` 設定済み: `.dart` 編集時の `fvm dart format` 自動実行、素の flutter/dart コマンドの自動ブロック、pubspec.yaml 編集時の依存固定リマインダー。fvm / git 基本コマンドは許可済み |
| Dart MCP | `.mcp.json` に公式 Dart MCP サーバー登録済み。analyze / dart fix / ホットリロード / widget inspector / ランタイムエラー取得 / テスト実行がツールとして使える。**アプリの動作確認・デバッグでは Bash より MCP ツールを優先すること** |

### 1.2 依存パッケージ（これ以外は追加禁止）

| パッケージ | 用途 |
|---|---|
| `path_provider` | アプリデータディレクトリの取得 |
| `uuid` | Emulator / Game の id 生成 |
| `desktop_drop` | ROM・画像ファイルのドラッグ&ドロップ |
| `file_selector` | ファイル選択ダイアログ（ROM・画像・実行ファイル） |
| `audioplayers` | めくり効果音の再生 |

`dev_dependencies` は `flutter_test` と `flutter_lints` のみ。

### 1.3 状態管理

追加パッケージは使わない。**`ChangeNotifier` + `ListenableBuilder`** のみで構成する。

- `LibraryModel extends ChangeNotifier` — ライブラリ全体（games / emulators / 選択状態 /
  検索文字列 / ソート順）を保持する単一のモデル。変更時に `notifyListeners()` して即保存。
- Riverpod / Bloc / Provider パッケージ等は使用しない（仕様の「シンプル」方針）。

### 1.4 ディレクトリ構成（固定）

```
lib/
  main.dart                     # エントリポイント、MaterialApp
  models/
    emulator.dart               # Emulator モデル + JSON 変換
    game.dart                   # Game モデル + JSON 変換
    library_data.dart           # library.json 全体の構造（games + emulators + 選択状態）
  services/
    app_paths.dart              # アプリデータディレクトリ（library.json / covers/ / saves/）の解決
    library_store.dart          # JSON 読み書き（原子的書込・破損時退避）
    launcher.dart               # 外部プロセス起動（.app 分岐含む）
    placeholder.dart            # プレースホルダー展開
    search.dart                 # 検索用の文字列正規化・マッチング
  ui/
    shelf/                      # 棚（Cover Flow）関連ウィジェット
    dialogs/                    # ゲーム登録/編集、エミュレータ編集、エラーダイアログ
    settings/                   # 設定画面
test/
  services/                     # services 層のユニットテスト（必須）
assets/
  sounds/flip.wav               # めくり効果音（Phase 6 で追加）
```

### 1.5 コーディング規約

- `fvm flutter analyze` の警告ゼロを維持する（各フェーズ完了条件に含む）。
- `.dart` 編集時のフォーマットはフックが自動適用する。コミット前に念のため `fvm dart format .` を実行する。
- コメント・UI 文言は日本語で良い。識別子は英語。

---

## 2. フェーズ計画

各フェーズは「タスク → 完了条件 → 検証方法」の順で完了させる。
**完了条件を満たさないまま次のフェーズに進んではならない。**

---

### Phase 0: プロジェクト初期化

**タスク**

1. `git init`（リポジトリ未初期化のため）。
2. リポジトリ直下で `fvm flutter create --platforms=macos,windows,linux --org com.bubio --project-name flipdisk .` を実行。
   ※ 既存の `docs/`, `CLAUDE.md`, `.claude/`, `.fvmrc`, `.gitignore` は保持したまま直下に展開する。
3. `.gitignore` を確認し、flutter create が生成した除外項目と既存の項目
   （`.fvm/`, `.claude/settings.local.json`）が両方含まれる状態に統合する。
4. §1.2 の依存パッケージを `pubspec.yaml` に追加し `fvm flutter pub get`。
5. §1.4 のディレクトリ骨格（空ファイルは作らず、ディレクトリのみ必要時に作成）を確認。
6. `CLAUDE.md` の開発コマンド節（記載済み）が実際に動くことを確認し、ずれていれば修正する。
7. 初回コミット。

**完了条件**

- `fvm flutter run -d macos` でデフォルトアプリが起動する。
- `fvm flutter analyze` 警告ゼロ、`fvm flutter test` がパスする。

**検証方法**: 上記コマンドを実行し出力を確認。

---

### Phase 1: データ層

**タスク**

1. `models/` に Emulator / Game / LibraryData を実装（仕様書 §6.1, §6.2 のフィールドのみ。
   `toJson` / `fromJson` 付き）。LibraryData には棚の状態復元用に
   `selectedGameId` と `sortOrder`、効果音設定 `soundEnabled` を含める
   （仕様書 §4.4「前回選択の復元」・§9「設定は効果音オン/オフのみ」の実装に必要な最小限）。
2. `services/app_paths.dart`: `path_provider` の `getApplicationSupportDirectory()` を基点に
   `library.json` / `covers/` / `saves/` のパスを解決。初回起動時にディレクトリを作成。
3. `services/library_store.dart`:
   - **読込**: `library.json` が無ければ空データ。JSON パース失敗時は
     `library.json.bak` へ退避（rename）してから空データで続行し、退避した旨を呼び出し元へ返す。
   - **保存**: 同一ディレクトリ内の一時ファイル（例 `library.json.tmp`）へ書いてから
     `rename` で置き換える（原子的書込。同一ボリューム内であること）。
   - 変更のたびに即時保存（LibraryModel から呼ぶ）。

**完了条件**

- ユニットテスト（`test/services/library_store_test.dart` ほか）がパスする:
  - モデルのシリアライズ往復（JSON → モデル → JSON が一致）
  - 保存 → 読込のラウンドトリップ
  - 破損 JSON を読むと `.bak` に退避され空データが返る
  - `lastPlayedAt` / `coverImage` が null のケース
- `fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test test/services/` を実行。

---

### Phase 2: 起動エンジン

**タスク**

1. `services/placeholder.dart`:
   - 入力: arguments 文字列、Game、app_paths。出力: `List<String>`（プロセス引数リスト）。
   - arguments を空白で引数リストへ分割**してから**各要素のプレースホルダーを展開する
     （展開後の値にスペースが含まれても 1 引数のまま。シェルは経由しない）。
   - 5 種のプレースホルダー（仕様書 §7 の定義通り）。`{save_dir}` は
     `saves/<game.id>/` を展開時に自動作成。
   - `{xxx}` 形式で未知のものが残っていたら例外を投げる（黙って無視しない）。
2. `services/launcher.dart`:
   - 起動前チェック: executable と romPath の存在確認。無ければ結果型
     （どのパスが無いか）を返し、UI 側でエラーダイアログ表示。
   - macOS で executable が `.app` で終わる場合:
     `Process.start('open', ['-a', executable, '--args', ...args])`
   - それ以外: `Process.start(executable, args, mode: ProcessStartMode.detached, workingDirectory: {working_dir}の値)`
   - 起動成功後に Game の `lastPlayedAt` を更新（呼び出し元の LibraryModel で行う）。
   - 起動したプロセスの監視・制御はしない。

**完了条件**

- ユニットテスト（`test/services/placeholder_test.dart` ほか）がパスする:
  - 5 種すべての展開結果
  - スペースを含むパスが 1 引数に保たれる
  - 未知プレースホルダー `{foo}` で例外
  - プレースホルダーなしの引数はそのまま通る
- launcher の存在チェック分岐のユニットテスト（存在しない executable / rom でエラー結果）。
- `fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test test/services/`。実プロセス起動は Phase 3 の手動確認で行う。

---

### Phase 3: 管理 UI（仮リスト表示で機能を通す）

このフェーズの目的は、棚 UI を作る前に「登録 → 起動」の全機能を動く状態にすること。
**見た目は仮で良い。**

**タスク**

1. `LibraryModel`（ChangeNotifier）を実装し、main.dart から
   `ListenableBuilder` で仮の `ListView`（タイトル + カバー縮小表示）を表示。
2. エミュレータ管理ダイアログ: 一覧・追加・編集・削除
   （name / executable / arguments。executable は `file_selector` で選択可能）。
3. ゲーム登録・編集ダイアログ: title / romPath / エミュレータ選択 / カバー画像。
   - カバー画像指定時は `covers/<game.id>.<ext>` へコピーして参照。
   - 削除時は確認ダイアログ + `covers/` の画像も削除。
4. D&D 登録: `desktop_drop` でウィンドウへの ROM ドロップを受け、登録ダイアログを
   ROM Path 入力済み・Title 初期値（拡張子なしファイル名）で開く。複数ドロップは順次処理。
   画像ファイル（png/jpg/jpeg/webp）を選択中ゲームへドロップした場合はカバー画像として取込。
5. 仮リストのダブルクリックで launcher を呼び、起動 + `lastPlayedAt` 更新 + 即時保存。
6. 起動失敗時のエラーダイアログ（何が・どのパスで失敗したか）。

**完了条件**

- 手動確認（macOS）で以下が通る:
  1. エミュレータを 1 件登録できる（例: `open` コマンドや任意のアプリで代用可）
  2. ROM ファイルを D&D → 登録ダイアログが開く → 登録される
  3. カバー画像を設定すると `covers/` にコピーされリストに表示される
  4. ダブルクリックでプロセスが起動し、`library.json` の `lastPlayedAt` が更新される
  5. 存在しないパスのゲームを起動するとエラーダイアログが出る
  6. アプリ再起動後もデータが残っている
- `fvm flutter analyze` 警告ゼロ、既存テストがパスする。

**検証方法**: 上記手動確認を実施し、`library.json` の中身も確認して報告する。

---

### Phase 4: 棚 UI（Cover Flow）

**タスク**

1. `ui/shelf/` に Cover Flow 型の棚を実装し、仮 ListView を置き換える（仕様書 §5.1）:
   - 中央に選択中ゲームを正面向きで大きく、左右に前後のパッケージを重ねて傾けて表示
     （`Transform` の 3D 回転 = `Matrix4` の `rotateY` + perspective）。
   - 画面下部に選択中ゲームのタイトル。
2. 画像未設定時のプレースホルダーケース: アセット画像ではなく Flutter 描画
   （ケース風の枠 + タイトル文字）で生成するウィジェット。
3. 操作の実装（仕様書 §5.3）:
   - ← / →: 選択移動。`Focus` + `KeyboardListener` またはショートカット API。
   - マウスホイール: `Listener` で `PointerScrollEvent` を拾い選択移動。
   - Home / End: 先頭 / 末尾へ。
   - Enter / 中央パッケージのダブルクリック: 起動。
   - 右クリック: 編集・削除のコンテキストメニュー。
4. この時点ではアニメーションは簡素で良い（Phase 6 で磨く）。選択移動が即時切替でも可。

**完了条件**

- 手動確認: 登録済みゲームが棚に重なって表示され、上記すべての操作が機能する。
  画像未設定ゲームがプレースホルダーケースで表示される。
- Phase 3 の機能（登録・編集・削除・起動）が棚 UI 上でも全部使える。
- `fvm flutter analyze` 警告ゼロ、既存テストがパスする。

**検証方法**: 手動確認 + スクリーンショットを報告。

---

### Phase 5: 検索・ソート・前回選択の復元

**タスク**

1. `services/search.dart`:
   - 正規化関数: 小文字化 + カタカナ→ひらがな変換
     （U+30A1–30F6 を −0x60 して U+3041–3096 へ。それ以外はそのまま）。
   - マッチ: 正規化したタイトルに正規化したクエリが部分一致すれば真。
2. 棚画面で文字をタイプすると検索バーが出現し、インクリメンタルに棚を絞り込む。
   `Esc` で解除して全件表示へ戻る（仕様書 §4.3）。
3. ソートトグル（仕様書 §4.4）:
   - 最近遊んだ順（既定）: `lastPlayedAt` 降順、null（未プレイ）はタイトル順で末尾。
   - タイトル順: 正規化タイトルの昇順。
   - トグル UI は棚画面の隅に小さく配置（ボタン 1 つ）。選択は `library.json` に保存。
4. 前回選択の復元: 選択ゲームの変更時に `selectedGameId` を保存し、起動時に復元。
   該当ゲームが削除済みなら先頭を選択。

**完了条件**

- ユニットテスト（`test/services/search_test.dart`）:
  - 大小文字無視の部分一致
  - カタカナのクエリでひらがなタイトルにヒットする（逆も）
  - ソート比較（lastPlayedAt 降順・null は末尾タイトル順）
- 手動確認: タイプで絞込み・Esc 解除・ソートトグル・再起動後に前回選択が復元される。
- `fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test` + 手動確認の報告。

---

### Phase 6: 磨き（アニメーション・効果音・設定画面）

**タスク**

1. めくりアニメーション（仕様書 §5.2）:
   - 選択移動時にケースが「パタッ」と倒れて次が起きる回転アニメーション。1 枚 150ms 前後。
   - `AnimationController` で実装。キー連打・ホイール連続時はアニメーション完了を
     待たずターゲットへ追従する（入力をキューに溜めない。現在位置から補間）。
2. 効果音:
   - 短いクリック音 `assets/sounds/flip.wav` を生成して同梱する
     （実装者が macOS 上で生成する。例: `ffmpeg` や `sox` で 30ms 程度のクリック音を合成。
     生成コマンドを README コメント等に残し、ユーザーが後日差し替え可能にする）。
   - めくりのたびに `audioplayers` で再生（低レイテンシ設定）。
3. 設定画面（仕様書 §9: 項目は 2 つのみ）:
   - エミュレータ管理（Phase 3 のダイアログへの導線）
   - 効果音オン/オフ（`library.json` に保存）
4. パフォーマンス確認: 数十件のダミーデータでめくり操作中に 60fps を維持できているか
   Flutter DevTools のパフォーマンスオーバーレイで確認。フレーム落ちする場合は
   `RepaintBoundary` の付与・画像の事前デコード（`precacheImage`）で対処。

**完了条件**

- 手動確認: めくりが約 150ms のアニメーション + 効果音付きで動作し、連打しても追従する。
  設定で効果音をオフにできる。
- パフォーマンスオーバーレイでめくり中のフレーム落ちが常態化していない。
- `fvm flutter analyze` 警告ゼロ、全テストパス。

**検証方法**: 手動確認・パフォーマンスオーバーレイの観察結果を報告。

---

### Phase 7: 統合確認・仕上げ

**タスク**

1. Bubilator を実機登録し、実 ROM の起動を確認する（仕様書 §8。Bubilator の
   パス・引数はユーザーに確認する）。
2. 非機能要件の確認（仕様書 §9）:
   - 数百件のダミーデータを投入し、アプリ起動 → 棚操作可能まで 1 秒以内を計測
     （ストップウォッチで良い）。超える場合は起動時処理を見直す。
3. `README.md` を作成: アプリ概要・ビルド方法・エミュレータ設定例（仕様書 §6.1 の例を転載）。
4. `CLAUDE.md` を最終更新: アーキテクチャ概要（models/services/ui の役割、
   library.json の場所）を追記。
5. リリースビルド確認: `fvm flutter build macos` が成功すること。

**完了条件**

- Bubilator で実ゲームが起動する。
- 起動 1 秒以内（数百件規模）。
- `fvm flutter build macos` 成功、`fvm flutter analyze` 警告ゼロ、全テストパス。

**検証方法**: 各項目の実測結果を報告。

---

## 3. 実装上の注意点集（ハマりどころ先回り）

| # | 注意点 |
|---|---|
| 1 | **かなカナ同一視**: カタカナ U+30A1–U+30F6 から 0x60 を引くとひらがな U+3041–U+3096。この範囲外（長音「ー」等）は変換しない |
| 2 | **ホイールイベント**: `GestureDetector` では取れない。`Listener(onPointerSignal:)` で `PointerScrollEvent` を判定し `scrollDelta.dy` の符号で方向を決める |
| 3 | **原子的書込**: 一時ファイルは `library.json` と同じディレクトリに作ること（別ボリュームだと rename が atomic にならない） |
| 4 | **macOS `.app` 起動**: `open -a <app> --args <引数...>` の形式。`--args` より後がアプリに渡る。`.app` を直接 `Process.start` しない |
| 5 | **プレースホルダー展開順序**: 「分割 → 展開」の順を守る。「展開 → 分割」だとスペース入りパスが壊れる |
| 6 | **キーボードフォーカス**: 棚に `Focus`(autofocus) を張ること。ダイアログを閉じた後にフォーカスが戻るかを必ず確認する |
| 7 | **文字タイプで検索開始**: 矢印キー等の制御キーと文字キーを区別する（`KeyEvent.character` が非 null かつ印字可能文字のときのみ検索開始） |
| 8 | **macOS サンドボックス**: flutter create 既定で App Sandbox が有効。任意パスの ROM 読取と `open` 実行のため、`macos/Runner/*.entitlements` の `com.apple.security.app-sandbox` を `false` にする（個人用ツールのため） |
| 9 | **画像キャッシュ**: 棚のスムーズなめくりのため、隣接数枚のカバーを `precacheImage` しておくと安定する（Phase 6 で必要になったときのみ） |
| 10 | **effect 音の連打**: `audioplayers` は同一プレイヤーの連続 play で音が途切れることがある。`AudioPlayer` を使い回すのではなく低レイテンシモード（`AudioContext` 設定）を確認する |

---

## 4. 進め方・報告

- フェーズ単位でコミットする（Phase 内でも意味のある単位で分けて良い）。
- 各フェーズ完了時に、完了条件の検証結果（テスト出力・手動確認内容・スクリーンショット）を
  ユーザーに報告してから次のフェーズへ進む。
- 仕様書・本書に定めのない判断が必要になったら、勝手に決めずユーザーに確認する
  （その際、推奨案を添えること）。

---

## 改訂履歴

| 版 | 日付 | 内容 |
|---|---|---|
| v1 | 2026-07-06 | 初版作成（Specification v2 に基づく） |
