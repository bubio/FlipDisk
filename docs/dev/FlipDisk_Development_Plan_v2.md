# FlipDisk 開発計画書 v2

本書は仕様書 v3 で追加された機能（ゲーム別起動パラメータ / D88 バンク自動判定 /
フォルダ一括取込 / XM8 対応）を、Phase 0〜7 実装済みの現行コードへ組み込む手順を定める。
実装者はこの計画書の順序・決定事項に従うこと。

---

## 0. 実装者への指示（最初に読むこと）

### 0.1 参照ドキュメント

| ドキュメント | 役割 |
|---|---|
| `docs/dev/FlipDisk_Specification_v3.md` | **仕様の正**。何を作るかはすべてここに従う |
| `docs/dev/FlipDisk_Development_Plan_v1.md` | Phase 0〜7（実装済み）の記録。§1・§3 の前提は本書でも有効 |
| `docs/dev/FlipDisk_Development_Concept_v1.md` | 背景・思想の理解用 |
| 本書 | どの順番で・どう作り・どう確認するか |

ドキュメント間に矛盾がある場合は **Specification v3 を正** とする。
本書と仕様書が矛盾する場合も仕様書を優先し、矛盾を発見したらユーザーに報告する。

### 0.2 実装の鉄則（v1 §0.2 を継承 + v3 で追加）

1. **仕様外の機能を追加しない。** 仕様書 §3.2（実装しないもの）と §3.3（将来候補）に
   挙げられたものは、たとえ実装が容易でも作らない。「あると便利」は禁止。
2. **データモデルにフィールドを追加しない。** 仕様書 §6 の定義がすべて
   （v3 での追加は `Emulator.paramDefs` と `Game.params` のみ）。
3. **依存パッケージを勝手に追加しない。** v1 §1.2 の 5 パッケージ + Flutter 公式パッケージ
   2 つ（`cupertino_ui` / `cupertino_icons`）+ `window_manager`（v3.11 でウィンドウ状態の
   保存・復元のためにユーザー承認のうえ追加）がすべて。
   `cupertino_ui` は Flutter 3.50 で `package:flutter/cupertino.dart` の代替となる公式分割パッケージ、
   `cupertino_icons` は同アイコンフォント。
   特に Shift_JIS デコードのために charset 系パッケージを追加してはならない（→ §3 注意点 11）。
4. **各フェーズの完了条件を検証してから次のフェーズへ進む。** 検証結果をユーザーに報告する。
5. 迷ったら「よりシンプルな方」を選ぶ。それでも迷ったらユーザーに聞く。
6. 【v3 新設】**エミュレータ固有の概念をコードに持ち込まない。**
   「system」「clock」「V2」等の語をモデル・サービス・UI のコードに書かない
   （これらはユーザーが paramDefs として登録するデータである）。
   例外は D88 ファイルフォーマットの知識のみで、`lib/services/d88.dart` に閉じ込める。
7. 【v3 新設】**後方互換を壊さない。** v2 形式の `library.json`
   （`paramDefs` / `params` フィールド無し）がそのまま読めること（仕様書 §6.4）。

### 0.3 環境の前提（v1 §1 から変更なし・要点のみ再掲）

- Flutter **3.50.2**（fvm 固定）。**必ず `fvm flutter` / `fvm dart` を使う**。
- 依存は path_provider / uuid / desktop_drop / file_selector / audioplayers /
  `cupertino_ui` / `cupertino_icons` / `window_manager` の 8 つ。
- 状態管理は `ChangeNotifier`（`LibraryModel`）+ `ListenableBuilder` のみ。
- `fvm flutter analyze` の警告ゼロを維持（各フェーズ完了条件に含む）。
- 動作確認・デバッグは Bash より **Dart MCP ツール**（analyze / ホットリロード /
  ランタイムエラー取得 / テスト実行）を優先する。
- 実 ROM ライブラリ: `/Volumes/CrucialX6/roms/PC8801 ROM 1240本/ＰＣ８８`（外付け SSD、
  五十音別サブフォルダ、d88 約 1,100 本）。動作確認対象エミュレータは
  **XM8（macOS 版, `/Applications/XM8.app` 想定。無ければユーザーに確認）**。

### 0.4 現行コードの地図（Phase 8〜13 で触る場所)

| ファイル | 現状 | v3 での変更 |
|---|---|---|
| `lib/models/emulator.dart` | id/name/executable/arguments | + `paramDefs`（Phase 8） |
| `lib/models/game.dart` | id/title/romPath/coverImage/emulatorId/lastPlayedAt | + `params`（Phase 8） |
| `lib/models/library_data.dart` | 全体構造 + 選択/ソート/効果音 | 変更なし（子モデル経由で拡張される） |
| `lib/services/placeholder.dart` | `expandArguments()`: 分割→展開、未知は例外 | パラメータ展開 + 空値トークン省略（Phase 9） |
| `lib/services/launcher.dart` | `launchGame()`: 存在チェック→展開→Process.start | `expandArguments` 呼出の追随修正のみ（Phase 9） |
| `lib/services/d88.dart` | （無い） | 新規: バンク解析（Phase 10） |
| `lib/library_model.dart` | 唯一の ChangeNotifier。add/update/delete/launch | paramDefs/params の受け渡し + `addGames` 一括追加（Phase 11, 12） |
| `lib/ui/dialogs/emulator_manager_dialog.dart` | 一覧 + `_EmulatorFormDialog`（name/executable/arguments） | + paramDefs 編集表（Phase 11） |
| `lib/ui/dialogs/game_dialog.dart` | `_GameDialog`（title/romPath/emulator/cover） | + 動的パラメータ欄（Phase 11） |
| `lib/main.dart` | `_LibraryViewState._handleDrop`: 画像/ROM の分岐 | + フォルダ分岐 → 一括取込（Phase 12） |

---

## 1. フェーズ計画

フェーズ番号は v1（Phase 0〜7）からの通し番号とする。
各フェーズは「タスク → 完了条件 → 検証方法」の順で完了させる。
**完了条件を満たさないまま次のフェーズに進んではならない。**

---

### Phase 8: データモデル拡張

仕様書 §6.1〜§6.4 を実装する。

**タスク**

1. `lib/models/param_def.dart` を新規作成:
   - `enum ParamType { choice, text, bank }`
   - `class ParamDef { String key; String label; ParamType type; List<String> choices; String defaultValue; }`
   - `toJson` / `fromJson`（`type` は enum 名の文字列で保存。未知値は `text` にフォールバック）。
   - 既存モデルと同様、**ロジックは持たせない**（検証は Phase 9 のサービス層で行う）。
2. `lib/models/emulator.dart`: `List<ParamDef> paramDefs` を追加。
   `fromJson` は `json['paramDefs']` が無ければ `[]`（後方互換）。
3. `lib/models/game.dart`: `Map<String, String> params` を追加。
   `fromJson` は `json['params']` が無ければ `{}`（後方互換）。
   JSON からは `Map<String, dynamic>` で来るため `.map((k, v) => MapEntry(k, v as String))` で変換。

**完了条件**

- ユニットテスト（`test/services/library_store_test.dart` への追加 or 新規モデルテスト）:
  - ParamDef を含む Emulator / params を含む Game のシリアライズ往復（JSON → モデル → JSON が一致）
  - **v2 形式 JSON（`paramDefs` / `params` キー無し）を読むと空配列 / 空 Map になる**
  - ParamDef の `type` に未知の文字列が入っていても落ちない
- 既存テスト全パス、`fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test`。

---

### Phase 9: 展開エンジン拡張

仕様書 §7（プレースホルダー仕様）を実装する。

**タスク**

1. `lib/services/placeholder.dart` の `expandArguments` のシグネチャを拡張し、
   Emulator（または `List<ParamDef> paramDefs` + `Map<String, String> params`）を受け取る。
   - 呼び出し元は `lib/services/launcher.dart` の 1 箇所（+ テスト）。追随修正する。
2. 展開規則（仕様書 §7.3 の 4 項をそのまま実装する）:
   - 分割 → 展開の順序、スペース入り値の非分割は現状維持。
   - `{key}` の値は `game.params[key]`、無ければ該当 `ParamDef.defaultValue`。
   - **空値トークン省略**: トークン内のいずれかのプレースホルダーが空文字列に展開された場合、
     そのトークン全体を結果リストから除外する。実装は `_expandToken` の戻り値を
     「展開結果 or 省略」を表せる形（例: `String?` を返し null = 省略）に変える。
     ※ 省略はプレースホルダー由来の空のみ。リテラルだけのトークンは空になり得ない
     （分割時に空要素は捨てている）ので判定はプレースホルダー展開値の空チェックだけで良い。
   - 未知プレースホルダー（組み込み 5 種にも paramDefs にも無い）は従来どおり
     `UnknownPlaceholderException`。
3. 同ファイル（または `services/` 内の適切な場所）に paramDefs の検証関数を追加
   （Phase 11 の Emulator 保存 UI から使う。仕様書 §6.3 / §7.2）:
   - key が `^[a-zA-Z0-9_]+$` にマッチすること
   - key が予約語（`rom`, `rom_dir`, `rom_name`, `save_dir`, `working_dir`）でないこと
   - key が定義内で重複しないこと
   - `choice` は choices が 1 つ以上あり、defaultValue が choices に含まれること
   - 違反時はエラーメッセージ（日本語）のリストを返す純関数とする

**完了条件**

- `test/services/placeholder_test.dart` の拡張がパス:
  - パラメータ展開（`params` の値が使われる / 未設定時は `defaultValue` にフォールバック）
  - 空値トークン省略: `{rom}#{bank2}` が bank2 空文字で丸ごと消え、他のトークンは残る
  - 仕様書 §8.1 の展開例そのもの:
    `--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}` が
    既定値（system=V2, clock=4, bank1=0, bank2=空）で
    `[--system, V2, --clock, 4, <rom>#0]` になる
  - 未知キー `{foo}` で例外（paramDefs が空の場合・ある場合の両方）
  - 既存 5 種のプレースホルダーの回帰テストが全部通る
- 検証関数のテスト（予約語 / 形式違反 / 重複 / choice の既定値不整合）。
- `fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test test/services/`。

---

### Phase 10: D88 バンク解析サービス

仕様書 §4.7 を実装する。

**タスク**

1. `lib/services/d88.dart` を新規作成:
   ```dart
   class D88Bank { final int number; final String name; }
   /// 解析失敗（D88 でない・壊れている）なら null。例外は投げない。
   Future<List<D88Bank>?> readD88Banks(String path)
   ```
2. D88 ヘッダの走査（各バンクについて）:
   - バンク先頭から 17 バイト = ディスク名（NUL 終端, Shift_JIS）
   - バンク先頭 + 0x1C から 4 バイト = そのバンクのサイズ（リトルエンディアン, ヘッダ込み）
   - 次バンクのオフセット = 現在オフセット + サイズ
   - ヘッダ 1 つは 0x2B0 バイト。`offset + 0x2B0 <= fileLength` の間ループ
   - **安全ガード**: サイズが `0x2B0` 未満、または `offset + size > fileLength` なら
     そこで打ち切る（壊れたファイルでの無限ループ・範囲外読取を防ぐ）
   - 読取は `RandomAccessFile` でヘッダ部分のみ行い、ファイル全体を読み込まない
     （1,100 本の一括取込で使うため。仕様書 §9 の取込性能要件）
3. ディスク名のデコード（→ §3 注意点 11）: ASCII（0x20–0x7E）はそのまま、
   半角カナ（0xA1–0xDF）は `+0xFEC0` して U+FF61–FF9F へ、それ以外のバイトは `?` に置換。
   制御文字・NUL 以降は捨てる。

**完了条件**

- `test/services/d88_test.dart` がパス（フィクスチャはテスト内で合成する。
  ヘッダ 0x2B0 バイト + ダミートラックデータの最小バイナリを組み立てれば良く、
  実 ROM ファイルをリポジトリに入れない）:
  - 1 バンク / 2 バンク / 7 バンクでバンク数と名前が取れる
  - ASCII 名・半角カナ名・2 バイト文字混じり名（`?` 置換）のデコード
  - サイズフィールドが 0 / ファイル末尾超えの壊れヘッダで null にならず取得済みバンクまで返す
    （先頭から壊れている場合は null）
  - D88 ですらないファイル（サイズ 100 バイト等）で null
- `fvm flutter analyze` 警告ゼロ。

**検証方法**: `fvm flutter test test/services/d88_test.dart`。加えて実ファイル 1 本
（例: `…/ＰＣ８８/あ/Ａ列車で行こう/Ａ列車で行こう.d88` → 2 バンク: SYSTEM, MAP）で
スポット確認し結果を報告する（SSD 未マウント時はユーザーに依頼）。

---

### Phase 11: パラメータ編集 UI

仕様書 §5.4 / §5.5 / §6.3 を実装する。

**タスク**

1. `lib/library_model.dart`:
   - `addEmulator` / `updateEmulator` で `paramDefs` を受け渡せるようにする。
   - `addGame` / `updateGame` で `params` を受け渡せるようにする。
2. `lib/ui/dialogs/emulator_manager_dialog.dart` の `_EmulatorFormDialog` に
   **paramDefs 編集表**を追加（仕様書 §5.4）:
   - 1 行 = 1 パラメータ。列: key / 表示名 / 種別（choice・text・bank のドロップダウン）/
     選択肢（choice のみ有効、`|` 区切りテキスト）/ 既定値。行の追加・削除ボタン。
   - 保存時に Phase 9 の検証関数でチェックし、エラーはダイアログ内に表示して保存を中断。
3. `lib/ui/dialogs/game_dialog.dart` の `_GameDialog` に**動的パラメータ欄**を追加（仕様書 §5.5）:
   - 選択中 Emulator の paramDefs から入力欄を生成:
     - `choice` → `DropdownButtonFormField`（choices から選択。空は選べない）
     - `text` → `TextField`（空可）
     - `bank` → ROM Path が `.d88` で Phase 10 の解析が成功したら
       「0: SYSTEM」「1: MAP」…形式 + 「なし（空）」の `DropdownButtonFormField`、
       失敗・非 D88 なら `TextField`（空可）
   - 初期値: 編集時は `game.params[key]`、新規登録時は `defaultValue`。
     ただし **bank 型は仕様書 §4.7 の自動判定を優先**: n 番目（1 始まり）の bank 型
     パラメータの初期値 = バンク n−1 が存在すればその番号、無ければ空
     （2 バンクの D88 なら 1 個目=0, 2 個目=1。1 バンクなら 1 個目=0, 2 個目=空）。
   - Emulator 切替時は入力欄を再構築（→ §3 注意点 15）。定義に無い既存 params の
     キーは**保持したまま表示しない**（保存時に消さない。仕様書 §5.5）。
   - ROM Path の変更（手入力・ファイル選択）時は D88 解析をやり直す。
4. 保存時: 入力欄の値を `game.params` に反映（choice は常に値あり、text/bank は空文字も保存して良いが、
   `defaultValue` と同じ値はマップから省いても良い — どちらでも仕様上等価。シンプルな方=全部保存で可）。

**完了条件**

- 手動確認（macOS, `fvm flutter run -d macos` または Dart MCP のホットリロード）:
  1. XM8 を仕様書 §8.1 の登録例どおり登録できる
     （Arguments: `--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}`、
     paramDefs: system/clock/bank1/bank2）
  2. 予約語 key（例: `rom`）や choices に無い既定値を保存しようとするとエラー表示される
  3. ゲーム登録ダイアログで XM8 を選ぶと system/clock/bank1/bank2 の欄が出る。
     2 バンク以上の D88 を ROM Path に指定すると bank1=0, bank2=1 が初期選択され、
     ドロップダウンにバンク名が出る
  4. 登録したゲームの起動引数が仕様書 §8.1 の展開例どおりになる
     （実 XM8 で起動するのが理想。XM8 が無い場合は placeholder のユニットテストと
     `open` コマンド等での代用確認で良い — 実機統合は Phase 13 で行う）
- `fvm flutter analyze` 警告ゼロ、全テストパス。

**検証方法**: 手動確認の内容 + スクリーンショットを報告。

---

### Phase 12: フォルダ一括取込

仕様書 §4.1.2 を実装する。

**タスク**

1. `lib/services/` に走査ロジックを新規作成（例: `bulk_import.dart`）。
   **ファイル列挙とタイトル決定は I/O と分離した純関数にしてテスト可能にする**:
   - ドロップされたディレクトリを再帰走査し、拡張子 `.d88` / `.m3u`
     （大文字小文字を区別しない）のファイルを列挙。それ以外は無視。
   - タイトル規則（仕様書 §4.1.2）: 同一フォルダ内に対象 ROM が 1 つだけなら
     **親フォルダ名**、複数あれば各**ファイル名（拡張子なし）**。
   - 結果は `(romPath, title)` のリスト。並びはパスの辞書順で安定させる。
2. `lib/library_model.dart` に **`addGames`（一括追加）** を新設:
   - `(title, romPath, params)` のリストと emulatorId を受け取り、全件追加後に
     `_persist()` を **1 回だけ**呼ぶ（→ §3 注意点 12）。
   - 既登録の romPath（完全一致）はスキップし、追加件数とスキップ件数を返す。
3. 取込ダイアログを `lib/ui/dialogs/` に新規作成（仕様書 §4.1.2 の流れ）:
   - Emulator 選択（必須・全件共通）+ 検出件数とタイトル初期値一覧のプレビュー + 実行ボタン。
   - 実行時、各 ROM について: bank 型 paramDefs があり ROM が `.d88` なら
     Phase 10 の解析で bank 初期値を自動設定（Phase 11 と同じ規則）。
     その他のパラメータは `defaultValue`（= params は空 Map で良い。展開時にフォールバックする）。
   - 完了後「登録 n 件 / スキップ m 件」を表示。
   - 1,100 本規模で UI が固まらないよう、解析ループ中は進捗表示
     （`LinearProgressIndicator` + 件数）を出し、適宜 `await` で イベントループへ制御を返す。
4. `lib/main.dart` の `_handleDrop`: ドロップされた各パスについて
   `FileSystemEntity.isDirectory()` で判定し、ディレクトリなら一括取込ダイアログへ
   （→ §3 注意点 14）。ファイルは従来どおり（画像 → カバー、その他 → 個別登録ダイアログ）。

**完了条件**

- ユニットテスト:
  - 走査ロジック: 「1 フォルダ 1 ROM → フォルダ名」「1 フォルダ複数 ROM → ファイル名」
    「非対象拡張子の無視」「大文字 `.D88` の検出」「再帰」
    （`Directory.systemTemp` にテスト用ツリーを作って検証）
  - `addGames`: 一括追加 + 重複スキップ + 保存が 1 回であること（保存回数を数えられる
    形にするか、追加後のファイル内容確認で代用）
- 手動確認: 実ライブラリのサブフォルダ（例: `…/ＰＣ８８/あ`、約 100 フォルダ）を
  ウィンドウへドロップ → プレビューに正しいタイトル → 取込完了 → 同じフォルダを
  再ドロップすると全件スキップされる。
- `fvm flutter analyze` 警告ゼロ、全テストパス。

**検証方法**: `fvm flutter test` + 手動確認の報告（登録/スキップ件数、`library.json` の抜粋）。

---

### Phase 13: 統合確認・仕上げ

仕様書 §8.1 / §9 の実運用確認。

**タスク**

1. **XM8 実機起動確認**（XM8 のインストール場所はユーザーに確認。既定想定は
   `/Applications/XM8.app`）:
   - 単独ディスク（bank2 空 → ドライブ 2 未使用）
   - 2 バンク: `…/あ/Ａ列車で行こう/Ａ列車で行こう.d88`（SYSTEM + MAP）
   - 多バンク: `…/あ/アークス２/アークス２.d88`（7 バンク。bank1=0, bank2=1）
   - system / clock をゲーム側で変更して起動が変わること（例: system=N で N-BASIC 起動）
2. **全量取込**: `…/ＰＣ８８` 直下をドロップして全量（d88 約 1,100 本）を取込み、
   以下を実測する（仕様書 §9）:
   - 取込所要時間（目標: 数十秒以内）
   - アプリ再起動 → 棚操作可能まで（目標: 1 秒以内）
   - 棚のめくり操作が 60fps を維持するか（パフォーマンスオーバーレイ）。
     1,100 件でフレーム落ちする場合は `ShelfView` の描画対象を可視範囲の前後数枚に
     間引く（既にそうなっていれば確認のみ）
3. `README.md` 更新: XM8 の登録例（仕様書 §8.1 の表を転載）と一括取込の使い方を追記。
4. `CLAUDE.md` 更新: アーキテクチャ概要に `d88.dart` / 一括取込 / paramDefs を追記。
   「データモデル（第一段階）」節も v3 のフィールドに合わせる。
5. リリースビルド確認: `fvm flutter build macos` が成功すること。

**完了条件**

- XM8 で上記 4 パターンの実ゲームが起動する。
- 全量取込後、起動 1 秒以内・めくり 60fps・取込数十秒以内。
- `fvm flutter build macos` 成功、`fvm flutter analyze` 警告ゼロ、全テストパス。

**検証方法**: 各項目の実測値・確認結果を報告。

---

## 2. 実装上の注意点集（ハマりどころ先回り）

v1 §3 の 1〜10 は引き続き有効。v3 の追加分:

| # | 注意点 |
|---|---|
| 11 | **Shift_JIS は `dart:convert` に無い**。charset 系パッケージの追加は禁止（鉄則 3）。D88 のディスク名は ASCII + 半角カナ（1 バイト 0xA1–0xDF → U+FF61–FF9F は `+0xFEC0`）のみ変換し、2 バイト文字の先行バイト（0x81–0x9F, 0xE0–0xEF）が来たらそのバイト以降の 2 バイトを `?` 1 文字に置換する。実ライブラリのバンク名は SYSTEM / DISK 1 等の ASCII が大半なのでこれで足りる |
| 12 | **一括登録で `addGame` をループで呼ばない**。`addGame` は 1 件ごとに `_persist()`（JSON 全書き + notifyListeners）が走るため、1,100 本で 1,100 回の全量書込になる。必ず `addGames` で最後に 1 回だけ保存する |
| 13 | **空値トークン省略は「プレースホルダー由来の空」だけが対象**。choice 型は defaultValue 必須で空にならないため `--system {system}` の 2 トークン構成が安全、という仕様 §7.3 の前提を実装でも崩さない（choice の空値を許す UI を作らない） |
| 14 | **desktop_drop はフォルダも `files` に入れて渡してくる**。`XFile.path` に対して `FileSystemEntity.isDirectory(path)`（async）で判定してから分岐する。拡張子だけで判定しない |
| 15 | **`DropdownButtonFormField` は再ビルドで `initialValue` の変更が反映されない**。ゲームダイアログで Emulator を切り替えたときは、パラメータ欄のウィジェットに Emulator id を含む `Key` を与えて作り直す（`game_dialog.dart` の既存 `initialValue` 利用箇所と同じ罠） |
| 16 | **D88 走査の停止条件**を厳密に: サイズフィールドが 0・0x2B0 未満・`offset + size > fileLength` のいずれかで打ち切り。壊れたファイルで無限ループ・範囲外読取しない |
| 17 | **D88 解析はヘッダのみ読む**（`RandomAccessFile.setPosition` + 必要バイトの `read`）。2.9MB のファイルでも読むのは数 KB。一括取込 1,100 本の性能はここで決まる |
| 18 | **実ライブラリは外付け SSD**（`/Volumes/CrucialX6`）。未マウント時の起動は既存の romNotFound エラーダイアログで足りる（新規対応を作らない）。テストがこのパスに依存しないようにする（実パス依存の確認は手動検証のみ） |
| 19 | **XM8 は `.app` なので既存 launcher の `open -a <app> --args ...` 分岐がそのまま使える**。launcher の変更は `expandArguments` のシグネチャ追随のみで、起動方式は変えない |
| 20 | **パス中の `#` / `:`**: XM8 は `<path>#<bank>` 区切りのため、パスに `#`・`:` を含む ROM は正しく解釈されない（仕様書 §4.6）。FlipDisk 側で検知・対処するコードは書かない（エミュレータ固有知識のため）。統合確認で遭遇したらファイル名変更で回避しユーザーに報告 |

---

## 3. 進め方・報告

- フェーズ単位でコミットする（Phase 内でも意味のある単位で分けて良い）。
- 各フェーズ完了時に、完了条件の検証結果（テスト出力・手動確認内容・スクリーンショット・実測値）を
  ユーザーに報告してから次のフェーズへ進む。
- 仕様書・本書に定めのない判断が必要になったら、勝手に決めずユーザーに確認する
  （その際、推奨案を添えること）。

---

## 改訂履歴

| 版 | 日付 | 内容 |
|---|---|---|
| v1 | 2026-07-06 | 初版（Specification v2 に基づく Phase 0〜7） |
| v2 | 2026-07-07 | Specification v3 対応（Phase 8〜13: パラメータ機構 / D88 解析 / 一括取込 / XM8 統合） |
