# FlipDisk

レトロゲーム用のゲームライブラリ兼ランチャー。エミュレータの統合環境は目指さず、
「ゲームを選び、適切なエミュレータで起動する」ことだけに徹する。

パッケージを少し重ねて表示し、左右キー/ホイールで「パタッ」とケースをめくる
Cover Flow 型の棚で、遊びたいゲームを選ぶ体験そのものを主役にしている。

## 主な機能

- ゲームライブラリ（登録・編集・削除）とパッケージ画像表示
- タイトル検索（大小文字・かなカナ表記ゆれを無視した部分一致）
- 最近遊んだ順 / タイトル順の並び替えと、前回選択していたゲームの復元
- ダブルクリック / Enter キーでの起動
- めくりアニメーションと効果音（設定でオフ可能）

エミュレータ制御 API・コントローラー管理・クラウド同期などは対象外。詳細は
[`docs/dev/FlipDisk_Specification_v2.md`](docs/dev/FlipDisk_Specification_v2.md) を参照。

## 開発環境

Flutter は [fvm](https://fvm.app/) で管理しており、`.fvmrc` によりバージョン
3.44.4 に固定されている。`flutter` / `dart` を直接呼ばず、必ず `fvm flutter` /
`fvm dart` を使うこと。

```bash
fvm flutter pub get               # 依存パッケージ取得
fvm flutter run -d macos          # アプリ実行
fvm flutter test                  # 全テスト
fvm flutter analyze               # 静的解析（警告ゼロを維持）
fvm dart format .                 # フォーマット
fvm flutter build macos           # リリースビルド
```

## データの保存場所

ライブラリ情報（登録したエミュレータ・ゲーム・棚の状態）は単一の JSON として
OS 標準のアプリデータディレクトリに保存される（macOS の例）。

```
~/Library/Application Support/com.bubio.flipdisk/library.json
~/Library/Application Support/com.bubio.flipdisk/covers/   # カバー画像
~/Library/Application Support/com.bubio.flipdisk/saves/    # {save_dir} 展開先
```

## エミュレータの設定

エミュレータは「実行ファイル」と「起動引数」だけで設定する。引数にはプレース
ホルダーを使い、起動時に ROM ごとの実際の値へ展開される。

| プレースホルダー | 展開内容 |
|---|---|
| `{rom}` | ROM ファイルの絶対パス |
| `{rom_dir}` | ROM の親ディレクトリの絶対パス |
| `{rom_name}` | ROM のファイル名（拡張子なし） |
| `{save_dir}` | `saves/<game.id>/` の絶対パス（初回起動時に自動作成） |
| `{working_dir}` | 起動プロセスの作業ディレクトリ（既定は `{rom_dir}`） |

### 設定例（[XM8](https://github.com/bubio/xm8mac) for macOS）

| フィールド | 値 |
|---|---|
| Name | `XM8` |
| Executable | `/Applications/xm8.app` |
| Arguments | `{rom}` |

`.app` バンドルを指定した場合は `open -a <app> --args <引数...>` 相当で起動される。
