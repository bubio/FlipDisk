import 'dart:ui' show Brightness;

/// アプリの外観。`library.json` には `name`（`system` / `light` / `dark`）で保存する。
enum AppThemeMode {
  /// OS の外観設定に従う（既定）。
  system(null),
  light(Brightness.light),
  dark(Brightness.dark);

  const AppThemeMode(this.brightness);

  /// [CupertinoThemeData.brightness] へ渡す値。`system` は null のままにして
  /// プラットフォームの明暗（`MediaQuery.platformBrightness`）へ委ねる。
  final Brightness? brightness;
}
