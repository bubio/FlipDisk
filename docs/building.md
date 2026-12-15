# FlipDisk開発ガイド

このリポジトリをクローンしてFlipDiskを開発する人向けのガイド。アプリの使い方は[ユーザーマニュアル](manual.md)を参照。

## 必要な環境

| 項目 | 要件 |
|---|---|
| Flutter | [fvm](https://fvm.app/)で管理（`.fvmrc`に3.50.2を固定） |
| Dart | 3.14（Flutterに同梱） |
| OS | macOS / Windows / Linux（第一ターゲットはmacOS） |
| ツールチェーン | macOS: Xcode、Windows: Visual Studio（Desktop development with C++）、Linux: GTK3開発パッケージ |

## セットアップ

```bash
git clone https://github.com/bubio/FlipDisk.git
cd FlipDisk
fvm install           # .fvmrcのFlutterを取得
fvm flutter pub get   # 依存パッケージ
```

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

変更を出す前に`analyze`と`test`が通る状態にしておくこと。

## リリースビルド

```bash
fvm flutter build macos
fvm flutter build windows
fvm flutter build linux
```

## コード構成

| パス | 役割 |
|---|---|
| `lib/models/` | データクラス（フィールドとJSON変換のみ） |
| `lib/services/` | 起動・保存・検索・D88解析などのロジック |
| `lib/library_model.dart` | 唯一の`ChangeNotifier`。UIからの操作はここを経由して永続化される |
| `lib/ui/` | 画面・ダイアログ・共通部品 |
| `test/` | 単体テストとウィジェットテスト |
