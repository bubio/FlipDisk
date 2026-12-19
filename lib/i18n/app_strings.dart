import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_language.dart';

export 'app_language.dart';

/// UI 文言の辞書。設定で選んだ言語（`LibraryData.language`）に応じて
/// 日本語 / 英語を返す。ユーザーが入力したデータ（ゲーム名・エミュレータ名など）
/// は翻訳しない。
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isJapanese => language == AppLanguage.ja;

  /// 直近の [AppStringsScope] から辞書を取る。スコープが無い場合（テストで
  /// ウィジェットを単体表示する場合など）は日本語を既定にする。
  static AppStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStringsScope>();
    return scope?.strings ?? const AppStrings(AppLanguage.ja);
  }

  // 共通
  String get close => isJapanese ? '閉じる' : 'Close';
  String get cancel => isJapanese ? 'キャンセル' : 'Cancel';
  String get save => isJapanese ? '保存' : 'Save';
  String get add => isJapanese ? '追加' : 'Add';
  String get edit => isJapanese ? '編集' : 'Edit';
  String get delete => isJapanese ? '削除' : 'Delete';
  String get ok => 'OK';
  String get searchHint => isJapanese ? '検索' : 'Search';
  String get menuBarrierLabel => isJapanese ? 'メニュー' : 'Menu';

  /// ファイルマネージャで ROM を表示するメニュー項目（OS ごとの名称）。
  String get revealInFileManager {
    if (isJapanese) {
      if (Platform.isMacOS) return 'Finderで開く';
      if (Platform.isWindows) return 'エクスプローラーで開く';
      return 'ファイルマネージャで開く';
    }
    if (Platform.isMacOS) return 'Reveal in Finder';
    if (Platform.isWindows) return 'Show in Explorer';
    return 'Open in File Manager';
  }

  // 設定
  String get settings => isJapanese ? '設定' : 'Settings';
  String get languageLabel => isJapanese ? '言語' : 'Language';
  String get themeLabel => isJapanese ? '外観' : 'Appearance';
  String get themeLight => isJapanese ? 'ライト' : 'Light';
  String get themeDark => isJapanese ? 'ダーク' : 'Dark';
  String get themeSystem => isJapanese ? 'システム設定に従う' : 'Use System Setting';
  String get japanese => '日本語';
  String get english => 'English';
  String get soundEffects => isJapanese ? '効果音' : 'Sound Effects';

  // メイン画面
  String get addGameSemantic => isJapanese ? 'ゲームを追加' : 'Add game';
  String get settingsSemantic => isJapanese ? '設定' : 'Settings';
  String get emptyLibraryHint => isJapanese
      ? 'ROM ファイルやゲームパッケージをドラッグ&ドロップして登録してください'
      : 'Drag and drop ROM files or game packages here to add games';

  // ソース一覧
  String get librarySection => isJapanese ? 'ライブラリ' : 'LIBRARY';
  String get allGames => isJapanese ? 'すべてのゲーム' : 'All Games';
  String get emulators => isJapanese ? 'エミュレータ' : 'Emulators';
  String get genres => isJapanese ? 'ジャンル' : 'Genres';
  String get publishers => isJapanese ? '発売元' : 'Publishers';
  String get none => isJapanese ? '（なし）' : '(None)';
  String sourceGenre(String value) =>
      isJapanese ? 'ジャンル: $value' : 'Genre: $value';
  String sourcePublisher(String value) =>
      isJapanese ? '発売元: $value' : 'Publisher: $value';

  // 一覧の列・並び順
  String get columnTitle => isJapanese ? 'タイトル' : 'Title';
  String get columnReleaseYear => isJapanese ? '発売年' : 'Year';
  String get columnPublisher => isJapanese ? '発売元' : 'Publisher';
  String get columnGenre => isJapanese ? 'ジャンル' : 'Genre';
  String get columnEmulator => isJapanese ? 'エミュレータ' : 'Emulator';
  String get columnLastPlayed => isJapanese ? '最終プレイ' : 'Last Played';

  // ステータスバー
  String get statusEmpty => isJapanese ? '0 本' : 'No games';
  String statusSelection(int total, int selected) =>
      isJapanese ? '$total 本中 $selected 本を選択' : '$selected of $total selected';
  String get noMatchingGames =>
      isJapanese ? '該当するゲームがありません' : 'No matching games';

  // 最終プレイの相対表示
  String get today => isJapanese ? '今日' : 'Today';
  String get yesterday => isJapanese ? '昨日' : 'Yesterday';
  String daysAgo(int days) => isJapanese ? '$days日前' : '$days days ago';

  // コンテキストメニュー・削除確認
  String get details => isJapanese ? '詳細' : 'Details';
  String get deleteGameTitle => isJapanese ? 'ゲームを削除' : 'Delete Game';
  String deleteGameMessage(String title) =>
      isJapanese ? '「$title」を削除しますか？' : 'Delete "$title"?';
  String get deletingGames => isJapanese ? '削除中…' : 'Deleting…';
  String deleteGamesMessage(int count) =>
      isJapanese ? '$count 件のゲームを削除しますか？' : 'Delete $count games?';

  // ゲーム登録・編集
  String get addGameTitle => isJapanese ? 'ゲームを追加' : 'Add Game';
  String get editGameTitle => isJapanese ? 'ゲームを編集' : 'Edit Game';
  String get titleField => isJapanese ? 'タイトル' : 'Title';
  String get romPathField => isJapanese ? 'ROM パス' : 'ROM Path';
  String duplicateRomPathError(String title) => isJapanese
      ? 'この ROM は「$title」として既に登録されています'
      : 'This ROM is already registered as "$title".';
  String get emulatorField => isJapanese ? 'エミュレータ' : 'Emulator';
  String get publisherField => isJapanese ? '発売元' : 'Publisher';
  String get genreField => isJapanese ? 'ジャンル' : 'Genre';
  String get releaseYearField => isJapanese ? '発売年' : 'Year';
  String get releaseMonthField => isJapanese ? '発売月' : 'Month';
  String get overviewField => isJapanese ? '概要' : 'Overview';
  String get chooseRom => isJapanese ? 'ROM を選択' : 'Choose ROM';
  String get chooseCoverImage => isJapanese ? 'カバー画像を選択' : 'Choose Cover Image';
  String get imageFileType => isJapanese ? '画像' : 'Images';
  String get launchParamsSection =>
      isJapanese ? '起動パラメータ' : 'Launch Parameters';
  String bulkEditTitle(int count) =>
      isJapanese ? '$count 件のゲームを編集' : 'Edit $count Games';
  String get bulkEditHint => isJapanese
      ? '変更する項目にチェックを入れてください。チェックのない項目は変更されません。'
      : 'Check the fields to change. Unchecked fields are left as they are.';
  String get bulkEditMixedValues => isJapanese ? '複数の値' : 'Multiple values';
  String get bulkEditing => isJapanese ? 'ゲームを更新中…' : 'Updating Games…';
  String get bankNone => isJapanese ? 'なし（空）' : 'None (empty)';

  // エミュレータ管理
  String get emulatorManager => isJapanese ? 'エミュレータ管理' : 'Emulator Manager';
  String get noEmulators =>
      isJapanese ? 'エミュレータ未登録' : 'No emulators registered';
  String get addEmulatorTitle => isJapanese ? 'エミュレータを追加' : 'Add Emulator';
  String get editEmulatorTitle => isJapanese ? 'エミュレータを編集' : 'Edit Emulator';
  String get nameField => isJapanese ? '名前' : 'Name';
  String get executableField => isJapanese ? '実行ファイル' : 'Executable';
  String get chooseExecutable => isJapanese ? '実行ファイルを選択' : 'Choose Executable';
  String get launchModeField => isJapanese ? '起動方式' : 'Launch Method';
  String get launchModeCommandLine => isJapanese ? 'コマンドライン' : 'Command Line';
  String get launchModeUrl => isJapanese ? 'URL スキーム' : 'URL Scheme';
  String get argumentsField => isJapanese ? '引数' : 'Arguments';
  String get urlTemplateField => isJapanese ? 'URL テンプレート' : 'URL Template';
  String get urlTemplateHint => '例: bubilator88://boot?arg=-{system}&arg={rom}';
  String get paramDefsSection =>
      isJapanese ? '起動パラメータ定義' : 'Launch Parameter Definitions';
  String get addParameter => isJapanese ? 'パラメータを追加' : 'Add Parameter';
  String get removeParameter => isJapanese ? 'パラメータを削除' : 'Remove Parameter';
  String get paramKey => isJapanese ? 'キー' : 'Key';
  String get paramLabel => isJapanese ? '表示名' : 'Display Name';
  String get paramType => isJapanese ? '種別' : 'Type';
  String get paramChoices => isJapanese ? '選択肢(|区切り)' : 'Choices (| separated)';
  String get paramDefault => isJapanese ? '既定値' : 'Default';

  // フォルダ一括取込
  String get folderImport => isJapanese ? 'フォルダ一括取込' : 'Import Folder';
  String importResult(int added, int skipped) => isJapanese
      ? '登録 $added 件 / スキップ $skipped 件'
      : 'Added $added / Skipped $skipped';
  String detectedCount(int count) =>
      isJapanese ? '検出件数: $count 件' : '$count ROM files found';
  String get noTargetRoms =>
      isJapanese ? '対象 ROM が見つかりませんでした' : 'No ROM files found';
  String get runImport => isJapanese ? '取込実行' : 'Import';

  // インポート（ゲームパッケージ）
  String get importGames => isJapanese ? 'インポート' : 'Import';
  String get importTitle => isJapanese ? 'ゲームをインポート' : 'Import Games';
  String importPackageCount(int count) =>
      isJapanese ? '$count 件のパッケージ' : '$count package(s)';
  String get importNoEmulators => isJapanese
      ? 'エミュレータが登録されていません。設定から追加してください。'
      : 'No emulators registered. Add one in Settings.';
  String importProgress(int done, int total) => '$done / $total';
  String importPackageResult(int succeeded, int failed) {
    if (failed == 0) {
      return isJapanese ? '$succeeded 件をインポートしました' : '$succeeded imported';
    }
    return isJapanese
        ? '$succeeded 件をインポートしました（$failed 件は失敗）'
        : '$succeeded imported ($failed failed)';
  }

  String get importDone => isJapanese ? '完了' : 'Done';
  String get importFailureTitle =>
      isJapanese ? 'インポートできませんでした' : 'Could Not Import';
  String get importFailureFileNotFound =>
      isJapanese ? 'ファイルが見つかりません' : 'File not found';
  String get importFailureInvalidZip =>
      isJapanese ? 'ZIP ファイルとして読み取れません' : 'Not a readable ZIP file';
  String get importFailureMissingMeta =>
      isJapanese ? 'meta.toml が見つかりません' : 'meta.toml not found';
  String get importFailureInvalidMeta =>
      isJapanese ? 'meta.toml を読み取れません' : 'Could not read meta.toml';
  String get importFailureUnsupportedSchemaVersion =>
      isJapanese ? '新しい形式のパッケージには対応していません' : 'This package uses a newer format';
  String get importFailureInvalidPath =>
      isJapanese ? 'パッケージ内のパスが安全ではありません' : 'Unsafe path in package';
  String get importFailureMissingGameFile =>
      isJapanese ? 'ゲームファイルが入っていません' : 'No game file in package';
  String get importFailureUnexpectedFile => isJapanese
      ? 'パッケージに想定外のファイルが含まれています'
      : 'Package contains unexpected files';
  String get importFailureMissingCover =>
      isJapanese ? 'カバー画像が見つかりません' : 'Cover image not found';
  String get importFailureInvalidD88 =>
      isJapanese ? 'D88 ファイルとして読み取れません' : 'Not a readable D88 file';
  String get importFailureWriteFailed =>
      isJapanese ? '保存に失敗しました' : 'Failed to save the import';
  String get importFailureAlreadyRegistered =>
      isJapanese ? '既に登録されています' : 'Already registered';

  // エクスポート（ゲームパッケージ）
  String get exportGames => isJapanese ? 'エクスポート' : 'Export';
  String get exportMenuLabel => isJapanese ? 'エクスポート...' : 'Export…';
  String get exportTitle => isJapanese ? 'ゲームをエクスポート' : 'Export Games';
  String exportProgress(int done, int total) => '$done / $total';
  String exportResult(int succeeded, int failed) {
    if (failed == 0) {
      return isJapanese ? '$succeeded 件を書き出しました' : '$succeeded exported';
    }
    return isJapanese
        ? '$succeeded 件を書き出しました（$failed 件は失敗）'
        : '$succeeded exported ($failed failed)';
  }

  String get exportDone => isJapanese ? '完了' : 'Done';
  String get exportFailureTitle =>
      isJapanese ? 'エクスポートできませんでした' : 'Could Not Export';
  String get exportFailureRomNotFound =>
      isJapanese ? 'ファイルが見つかりません' : 'File not found';
  String get exportFailureInvalidD88 =>
      isJapanese ? 'D88 ファイルとして読み取れません' : 'Not a readable D88 file';
  String get exportFailureEmptyPlaylist => isJapanese
      ? 'M3U に D88 が含まれていません'
      : 'The M3U playlist contains no D88 files';
  String get exportFailurePlaylistEntryUnsupported =>
      isJapanese ? 'M3U の参照先が D88 ではありません' : 'An M3U entry is not a D88 file';
  String get exportFailureWriteFailed =>
      isJapanese ? '書き出しに失敗しました' : 'Failed to write the package';

  // エラー表示
  String get launchFailedTitle => isJapanese ? '起動に失敗しました' : 'Failed to Launch';
  String executableNotFound(String path) =>
      isJapanese ? '実行ファイルが見つかりません:\n$path' : 'Executable not found:\n$path';
  String romNotFound(String path) =>
      isJapanese ? 'ROM ファイルが見つかりません:\n$path' : 'ROM file not found:\n$path';
  String processStartFailed(String path) => isJapanese
      ? 'プロセスの起動に失敗しました:\n$path'
      : 'Failed to start the process:\n$path';
  String get unknownError =>
      isJapanese ? '不明なエラーが発生しました。' : 'An unknown error occurred.';
  String get fileManagerFailedTitle =>
      isJapanese ? 'ファイルマネージャを開けませんでした' : 'Could Not Open File Manager';

  // 詳細画面
  String get backToLibrary => isJapanese ? 'ライブラリへ戻る' : 'Back to Library';
  String get launch => isJapanese ? '起動' : 'Launch';
  String lastPlayedChip(String date) =>
      isJapanese ? '最終プレイ  $date' : 'Last played  $date';

  /// 発売年月の表示（詳細画面）。英語は月名を使う。
  String releaseLabel(int year, int? month) {
    if (month == null) return isJapanese ? '$year年' : '$year';
    if (isJapanese) return '$year年${month.toString().padLeft(2, '0')}月';
    if (month < 1 || month > 12) return '$year/$month';
    return '${_englishMonths[month - 1]} $year';
  }

  // 起動パラメータ定義の検証
  String validationKeyInvalid(String key) => isJapanese
      ? 'キー「$key」は英数字と _ のみ使用できます'
      : 'Key "$key" may only contain letters, digits, and _.';
  String validationKeyReserved(String key) => isJapanese
      ? 'キー「$key」は予約語のため使用できません'
      : 'Key "$key" is reserved and cannot be used.';
  String validationKeyDuplicate(String key) =>
      isJapanese ? 'キー「$key」が重複しています' : 'Key "$key" is duplicated.';
  String validationChoiceRequired(String key) => isJapanese
      ? 'キー「$key」は choice 型のため選択肢が 1 つ以上必要です'
      : 'Key "$key" is choice type, so at least one choice is required.';
  String validationDefaultNotInChoices(String key) => isJapanese
      ? 'キー「$key」の既定値は選択肢のいずれかである必要があります'
      : 'The default value for "$key" must be one of its choices.';
}

const _englishMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// 現在の表示言語をウィジェットツリーへ配る。`CupertinoApp.builder` で
/// Navigator の外側（ダイアログも参照できる位置）に置く。
class AppStringsScope extends InheritedWidget {
  const AppStringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final AppStrings strings;

  @override
  bool updateShouldNotify(AppStringsScope oldWidget) =>
      oldWidget.strings.language != strings.language;
}
