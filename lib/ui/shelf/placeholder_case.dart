import 'package:cupertino_ui/cupertino_ui.dart';

/// カバー画像未設定時のケース。アセット画像は使わず Flutter 描画のみで
/// 「ケース風の枠 + タイトル文字」を生成する（仕様書 §10 v1決定事項 #2）。
class PlaceholderCase extends StatelessWidget {
  const PlaceholderCase({
    super.key,
    required this.title,
    this.width = 180,
    this.height = 250,
    this.opacity = 1.0,
  });

  final String title;
  final double width;
  final double height;

  /// フローで奥のケースほど薄く見せるための透過。色に直接反映する
  /// （Opacity レイヤーは背表紙の描画を切ってしまうため使わない）。
  final double opacity;

  @override
  Widget build(BuildContext context) {
    Color fade(Color color) => color.withValues(alpha: color.a * opacity);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            fade(const Color(0xFF546E7A)),
            fade(const Color(0xFF263238)),
          ],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fade(const Color(0x42FFFFFF)), width: 2),
      ),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fade(CupertinoColors.white),
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }
}
