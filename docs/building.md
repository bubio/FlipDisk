# FlipDisk 開発ガイド

このリポジトリをクローンして FlipDisk を開発する人向けのガイド。
アプリの使い方は[ユーザーマニュアル](manual.md)を参照。

## 必要な環境

| 項目 | 要件 |
|---|---|
| Flutter | [fvm](https://fvm.app/) で管理（`.fvmrc` に 3.50.2 を固定） |
| Dart | 3.14（Flutter に同梱） |
| OS | macOS / Windows / Linux（第一ターゲットは macOS） |
| ツールチェーン | macOS: Xcode、Windows: Visual Studio（Desktop development with C++）、Linux: GTK3 開発パッケージ |

## セットアップ

```bash
git clone --recurse-submodules https://github.com/bubio/FlipDisk.git
cd FlipDisk
fvm install           # .fvmrc の Flutter を取得
fvm flutter pub get   # 依存パッケージ
```

`docs/dev` は仕様書・開発計画書をまとめたサブモジュール。内部ドキュメントが不要なら
`--recurse-submodules` は省略できる（後から `git submodule update --init` でも取得できる）。

## 実行

```bash
fvm flutter run -d macos     # macOS
fvm flutter run -d windows   # Windows
fvm flutter run -d linux     # Linux
```

## テストと静的解析

```bash
fvm flutter test                                        # 全テスト
fvm flutter test test/services/placeholder_test.dart    # 単一ファイル
fvm flutter analyze                                     # 警告ゼロを維持する
fvm dart format .                                       # フォーマット
```

変更を出す前に `analyze` と `test` が通る状態にしておくこと。

## リリースビルド

```bash
fvm flutter build macos
fvm flutter build windows
fvm flutter build linux
```

## コード構成

| パス | 役割 |
|---|---|
| `lib/models/` | データクラス（フィールドと JSON 変換のみ） |
| `lib/services/` | 起動・保存・検索・D88 解析などのロジック |
| `lib/library_model.dart` | 唯一の `ChangeNotifier`。UI からの操作はここを経由して永続化される |
| `lib/ui/` | 画面・ダイアログ・共通部品 |
| `test/` | 単体テストとウィジェットテスト |

## 開発方針

- **スコープを広げない**。FlipDisk は「ゲームを選び、登録したエミュレータで起動する」
  ことだけを担う。プラグイン、クラウド同期、エミュレータ制御 API、コントローラー管理、
  エミュレータ設定管理は対象外
- **エミュレータ固有のコードを書かない**。エミュレータは「実行ファイル + 起動引数 +
  起動パラメータ定義」の登録だけで対応する
- 依存パッケージは意図的に最小限に保つ。追加が必要な場合は事前に相談する
- 仕様は `docs/dev/FlipDisk_Specification_v3.md` を正とし、実装は
  `docs/dev/FlipDisk_Development_Plan_v2.md` の手順に従う
