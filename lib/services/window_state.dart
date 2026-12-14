import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:window_manager/window_manager.dart';

import '../library_model.dart';
import '../models/window_state.dart';

/// 起動時に保存済みのウィンドウ枠を復元する（仕様書 §6.4）。
/// 保存が無ければ 1280×720 で画面中央に置く。ネイティブウィンドウが無い
/// 環境（テストなど）では何もしない。
void restoreWindowState(LibraryModel model) {
  final window = _currentWindow();
  if (window == null) return;
  window.minimumSize = const Size(720, 540).toNative();
  final saved = model.windowState;
  if (saved == null) {
    window.setSize(const Size(1280, 720).toNative(), false);
    window.center();
    return;
  }
  window.bounds = Rect.fromLTWH(
    saved.x,
    saved.y,
    saved.width,
    saved.height,
  ).toNative();
  if (saved.maximized) window.maximize();
}

/// ウィンドウの移動・リサイズ・最大化を監視し、`library.json` へ保存する。
///
/// イベントはドラッグ中に連続して届くため、最後の変化から [debounce] 後に
/// 1 回だけ書き込む。最大化中は枠が復元用ではないので、直前の通常時の枠を
/// 最大化フラグと一緒に保存する。
class WindowStatePersistence {
  WindowStatePersistence._(this._window, this._model) {
    _normalBounds = _window.bounds.toRect();
    _listenerId = _window.addListener(_handleEvent);
  }

  static const Duration debounce = Duration(milliseconds: 400);

  final Window _window;
  final LibraryModel _model;

  ListenerId? _listenerId;
  Timer? _timer;
  Rect? _normalBounds;

  /// 監視を開始する。ネイティブウィンドウが無い環境では null を返す。
  static WindowStatePersistence? attach(LibraryModel model) {
    final window = _currentWindow();
    if (window == null) return null;
    return WindowStatePersistence._(window, model);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    final listenerId = _listenerId;
    if (listenerId != null) _window.removeListener(listenerId);
    _listenerId = null;
  }

  void _handleEvent(WindowEvent event) {
    if (event is WindowMovedEvent ||
        event is WindowResizedEvent ||
        event is WindowMaximizedEvent ||
        event is WindowRestoredEvent ||
        event is WindowEnteredFullScreenEvent ||
        event is WindowExitedFullScreenEvent) {
      _capture();
    }
  }

  void _capture() {
    final bounds = _window.bounds.toRect();
    final maximized = _window.isMaximized;
    // 最大化・フルスクリーン中の枠は復元用ではないので、直前の通常時の枠を残す。
    // （フルスクリーンは保存対象にせず、通常時の枠で次回を開く。）
    if (!maximized && !_window.isFullScreen) _normalBounds = bounds;
    final normal = maximized || _window.isFullScreen
        ? (_normalBounds ?? bounds)
        : bounds;
    _model.updateWindowState(
      WindowState(
        x: normal.left,
        y: normal.top,
        width: normal.width,
        height: normal.height,
        maximized: maximized,
      ),
    );
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(_model.persistNow()));
  }
}

/// アプリのウィンドウ。テストなどネイティブウィンドウを持たない環境では、
/// FFI のロードに失敗するか null が返るため、どちらも「無い」として扱う。
Window? _currentWindow() {
  // flutter test の flutter_tester にはネイティブウィンドウが無く、
  // ウィンドウ API を呼ぶと応答が返らないことがあるため触らない。
  if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
  try {
    return WindowManager.instance.getCurrent();
  } catch (_) {
    return null;
  }
}
