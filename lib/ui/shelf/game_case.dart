import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../library_model.dart';
import '../../models/game.dart';
import 'placeholder_case.dart';

/// フローのカードと詳細画面のカバーを Hero で繋ぐためのタグ。
String gameCoverHeroTag(String gameId) => 'game-cover-$gameId';

/// ケースの厚み（背表紙の幅）。カバー幅に対する比率で決める。
double caseSpineWidth(double width) => (width * 0.10).clamp(7.0, 24.0);

/// 透過を色そのものに落とす。ケースに 1 枚の Opacity レイヤーを張ると、
/// カバーの外へはみ出す背表紙がレイヤーの境界で切れてしまうため使わない。
Color _fade(Color color, double opacity) =>
    color.withValues(alpha: color.a * opacity);

/// カバー画像があればそれを、無ければ [PlaceholderCase] を表示するケース。
class GameCase extends StatelessWidget {
  const GameCase({
    super.key,
    required this.model,
    required this.game,
    this.width = 180,
    this.height = 250,
    this.opacity = 1.0,
  });

  final LibraryModel model;
  final Game game;
  final double width;
  final double height;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final coverImage = game.coverImage;
    if (coverImage == null) {
      return PlaceholderCase(
        title: game.title,
        width: width,
        height: height,
        opacity: opacity,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.file(
        File('${model.paths.coversDir.path}/$coverImage'),
        width: width,
        height: height,
        fit: BoxFit.cover,
        opacity: AlwaysStoppedAnimation(opacity),
      ),
    );
  }
}

/// 正面のカバーの片側に背表紙の面を 90° 立てた「厚みのあるケース」。
/// フローで左右に傾けたときに背表紙が姿を現し、タイトルが縦向きで見える。
/// 中央（角度 0）では面が真横を向くため見えない。
class GameCaseWithSpine extends StatelessWidget {
  const GameCaseWithSpine({
    super.key,
    required this.model,
    required this.game,
    required this.width,
    required this.height,
    required this.spineOnLeft,
    this.opacity = 1.0,
  });

  final LibraryModel model;
  final Game game;
  final double width;
  final double height;

  /// 背表紙を左側に出すか（右側に出すか）。フローの中央から見た向き。
  final bool spineOnLeft;

  final double opacity;

  @override
  Widget build(BuildContext context) {
    final thickness = caseSpineWidth(width);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          GameCase(
            model: model,
            game: game,
            width: width,
            height: height,
            opacity: opacity,
          ),
          // 背表紙はカバーの外側の辺を折り目にして、奥行き方向へ 90° 倒す。
          // 傾けるとカバーより外側に面が現れ、タイトルが読めるようになる。
          Positioned.fill(
            child: IgnorePointer(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(
                    spineOnLeft ? -width / 2 : width / 2,
                    0.0,
                    thickness / 2,
                    1.0,
                  )
                  ..rotateY(spineOnLeft ? math.pi / 2 : -math.pi / 2),
                child: Center(
                  child: SizedBox(
                    width: thickness,
                    height: height,
                    child: _CaseSpineFace(
                      title: game.title,
                      thickness: thickness,
                      hingeOnLeft: !spineOnLeft,
                      opacity: opacity,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 背表紙の面。ケースのプラスチックらしい暗い地に、タイトルを縦向きで置く。
class _CaseSpineFace extends StatelessWidget {
  const _CaseSpineFace({
    required this.title,
    required this.thickness,
    required this.hingeOnLeft,
    required this.opacity,
  });

  final String title;
  final double thickness;

  /// カバーと接する折り目が左右どちら側か（面の外側の縁を暗くする）。
  final bool hingeOnLeft;

  final double opacity;

  @override
  Widget build(BuildContext context) {
    final hinge = hingeOnLeft ? Alignment.centerLeft : Alignment.centerRight;
    final outer = hingeOnLeft ? Alignment.centerRight : Alignment.centerLeft;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _fade(const Color(0xFF464D54), opacity),
            _fade(const Color(0xFF252A2F), opacity),
            _fade(const Color(0xFF121518), opacity),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
      child: DecoratedBox(
        // 折り目の側を明るく、外側の縁を落として丸みを感じさせる。
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: outer,
            end: hinge,
            colors: [
              _fade(const Color(0x4D000000), opacity),
              _fade(const Color(0x00000000), opacity),
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 折り目とカバーの境目を 1 本の線で区切る。
            Align(
              alignment: hinge,
              child: Container(
                width: 1,
                color: _fade(const Color(0x4DFFFFFF), opacity),
              ),
            ),
            Center(
              child: RotatedBox(
                quarterTurns: 1,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: (thickness * 0.56).clamp(6.0, 12.0),
                    height: 1.0,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: _fade(const Color(0xE6FFFFFF), opacity),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
