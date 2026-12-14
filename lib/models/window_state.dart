/// ウィンドウの位置・大きさ・最大化状態（仕様書 §6.4）。
/// 座標はウィンドウ枠（タイトルバーを含む）の左上を画面座標で持つ。
class WindowState {
  const WindowState({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = false,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final bool maximized;

  /// 保存値が壊れている（数値でない / 非有限 / 大きさが 0 以下）場合は null。
  static WindowState? fromJson(Object? json) {
    if (json is! Map) return null;
    final x = _readDouble(json['x']);
    final y = _readDouble(json['y']);
    final width = _readDouble(json['width']);
    final height = _readDouble(json['height']);
    if (x == null || y == null || width == null || height == null) {
      return null;
    }
    if (width <= 0 || height <= 0) return null;
    return WindowState(
      x: x,
      y: y,
      width: width,
      height: height,
      maximized: json['maximized'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'maximized': maximized,
  };

  @override
  bool operator ==(Object other) =>
      other is WindowState &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.maximized == maximized;

  @override
  int get hashCode => Object.hash(x, y, width, height, maximized);
}

double? _readDouble(Object? value) {
  if (value is! num) return null;
  final result = value.toDouble();
  return result.isFinite ? result : null;
}
