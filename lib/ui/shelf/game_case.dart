import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../library_model.dart';
import '../../models/game.dart';
import 'placeholder_case.dart';

/// フローのカードと詳細画面のカバーを Hero で繋ぐためのタグ。
String gameCoverHeroTag(String gameId) => 'game-cover-$gameId';

/// カバー画像があればそれを、無ければ [PlaceholderCase] を表示するケース。
class GameCase extends StatelessWidget {
  const GameCase({
    super.key,
    required this.model,
    required this.game,
    this.width = 180,
    this.height = 250,
  });

  final LibraryModel model;
  final Game game;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final coverImage = game.coverImage;
    if (coverImage == null) {
      return PlaceholderCase(title: game.title, width: width, height: height);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.file(
        File('${model.paths.coversDir.path}/$coverImage'),
        width: width,
        height: height,
        fit: BoxFit.cover,
      ),
    );
  }
}
