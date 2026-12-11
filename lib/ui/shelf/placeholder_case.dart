import 'package:cupertino_ui/cupertino_ui.dart';

/// カバー画像未設定時のケース。アセット画像は使わず Flutter 描画のみで
/// 「ケース風の枠 + タイトル文字」を生成する（仕様書 §10 v1決定事項 #2）。
class PlaceholderCase extends StatelessWidget {
  const PlaceholderCase({
    super.key,
    required this.title,
    this.width = 180,
    this.height = 250,
  });

  final String title;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF546E7A), Color(0xFF263238)],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x42FFFFFF), width: 2),
      ),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: CupertinoColors.white,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }
}
