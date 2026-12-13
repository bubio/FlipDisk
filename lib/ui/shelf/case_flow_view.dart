import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';

import '../../library_model.dart';
import '../../models/game.dart';
import 'game_case.dart';

/// 1 枚あたりのめくり時間（仕様書 §5.2）。
const _flipDurationPerCard = Duration(milliseconds: 150);
const _flipDurationMax = Duration(milliseconds: 900);

/// Cover Flow 型のケース表示（仕様書 §5.1）。中央に選択中ゲームを正面向きで
/// 大きく、左右に前後のパッケージを重ねて傾けて表示する。中央カバーの下には
/// 淡い反射を描く（iTunes 風）。検索・一覧・ファイル操作は呼び出し側が持つ。
class CaseFlowView extends StatefulWidget {
  const CaseFlowView({
    super.key,
    required this.model,
    required this.games,
    required this.selectedIndex,
    required this.onSelect,
    required this.onLaunch,
    required this.onOpenDetail,
    required this.onContextMenu,
  });

  final LibraryModel model;
  final List<Game> games;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ValueChanged<Game> onLaunch;
  final ValueChanged<Game> onOpenDetail;
  final void Function(Game game, Offset globalPosition) onContextMenu;

  @override
  State<CaseFlowView> createState() => _CaseFlowViewState();
}

class _CaseFlowViewState extends State<CaseFlowView>
    with SingleTickerProviderStateMixin {
  AudioPlayer? _flipPlayer;

  late final AnimationController _flipController;
  Animation<double> _flipAnimation = const AlwaysStoppedAnimation(0);

  /// 棚の中央位置（アニメーション中は選択インデックスへ連続的に補間される値）。
  double _animatedCenter = 0;

  /// 直近にアニメーション先として設定した選択インデックス。検索やソース切替
  /// など、ユーザーのめくり操作を介さない選択変化はアニメーションさせず即座に
  /// 反映する。
  int _lastAnimatedTarget = -1;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(vsync: this)
      ..addListener(() {
        setState(() => _animatedCenter = _flipAnimation.value);
      });
    final index = widget.selectedIndex;
    _animatedCenter = index < 0 ? 0 : index.toDouble();
    _lastAnimatedTarget = index;
  }

  @override
  void didUpdateWidget(covariant CaseFlowView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.selectedIndex;
    if (index < 0 || index == oldWidget.selectedIndex) return;
    // 一覧クリックなど外からの選択変更は、近距離（可視範囲内）なら
    // めくるアニメーションで追従し、絞り込みで大きく飛ぶ場合は即座に合わせる。
    if ((_animatedCenter - index).abs() <= 8) {
      _animateCenterTo(index);
    } else {
      _animatedCenter = index.toDouble();
      _lastAnimatedTarget = index;
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    _flipPlayer?.dispose();
    super.dispose();
  }

  /// 効果音は実際にめくったときだけ遅延生成する（テスト環境など、
  /// オーディオが無い環境でも起動・表示を妨げないため）。
  Future<void> _playFlipSound() async {
    if (!widget.model.soundEnabled) return;
    try {
      final player = _flipPlayer ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency);
      await player.play(AssetSource('sounds/flip.wav'));
    } catch (_) {
      // 効果音が再生できない環境でも操作は継続する。
    }
  }

  /// [target] へ現在位置から補間するめくりアニメーションを開始する（仕様書 §5.2）。
  /// 連打時はアニメーション完了を待たず現在位置から新しい目標へ追従する。
  void _animateCenterTo(int target) {
    final start = _animatedCenter;
    _lastAnimatedTarget = target;
    final distance = (target - start).abs();
    if (distance < 0.001) return;
    _flipAnimation = Tween<double>(
      begin: start,
      end: target.toDouble(),
    ).animate(CurvedAnimation(parent: _flipController, curve: Curves.easeOut));
    final duration = _flipDurationPerCard * distance;
    _flipController
      ..duration = duration > _flipDurationMax ? _flipDurationMax : duration
      ..forward(from: 0);
    unawaited(_playFlipSound());
  }

  void _selectIndex(int index) {
    if (index < 0 ||
        index >= widget.games.length ||
        index == widget.selectedIndex) {
      return;
    }
    _animateCenterTo(index);
    widget.onSelect(index);
  }

  void _moveSelection(int delta) {
    if (widget.games.isEmpty) return;
    final newIndex = (widget.selectedIndex + delta).clamp(
      0,
      widget.games.length - 1,
    );
    _selectIndex(newIndex);
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy.abs() > event.scrollDelta.dx.abs()
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    if (delta > 0) {
      _moveSelection(1);
    } else if (delta < 0) {
      _moveSelection(-1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.games;
    final selectedIndex = widget.selectedIndex;

    // ソート・検索・ソース切替など、ユーザーのめくり操作を介さない選択変化は
    // アニメーションさせず即座に位置を合わせる。
    if (selectedIndex >= 0 && selectedIndex != _lastAnimatedTarget) {
      _animatedCenter = selectedIndex.toDouble();
      _lastAnimatedTarget = selectedIndex;
    }

    if (games.isEmpty || selectedIndex < 0) {
      return Center(
        child: Text(
          '該当するゲームがありません',
          style: TextStyle(
            fontSize: 13,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.secondaryLabel,
              context,
            ),
          ),
        ),
      );
    }

    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // タイトル 1 行分を下に確保し、残りをカバーと反射に使う。
          const titleArea = 30.0;
          final available = (constraints.maxHeight - titleArea - 8).clamp(
            90.0,
            400.0,
          );
          final cardHeight = (available / 1.35).clamp(110.0, 280.0);
          final cardWidth = cardHeight * 0.72;
          final spacing = cardWidth * 0.55;
          final reflectionHeight = cardHeight * 0.35;

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: SizedBox(
                    height: cardHeight + reflectionHeight + 8,
                    child: _buildCoverFlow(
                      games,
                      _animatedCenter,
                      cardWidth,
                      cardHeight,
                      reflectionHeight,
                      spacing,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: titleArea,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      games[selectedIndex].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: CupertinoDynamicColor.resolve(
                          CupertinoColors.label,
                          context,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCoverFlow(
    List<Game> games,
    double center,
    double cardWidth,
    double cardHeight,
    double reflectionHeight,
    double spacing,
  ) {
    const maxSideItems = 8;

    final centerRound = center.round();
    final indices = [
      for (
        var i = centerRound - maxSideItems;
        i <= centerRound + maxSideItems;
        i++
      )
        if (i >= 0 && i < games.length) i,
    ]..sort((a, b) => (b - center).abs().compareTo((a - center).abs()));

    return SizedBox(
      width: double.infinity,
      child: ClipRect(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            for (final index in indices)
              _buildCard(
                games[index],
                index,
                index - center,
                cardWidth,
                cardHeight,
                reflectionHeight,
                spacing,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(
    Game game,
    int index,
    double offset,
    double width,
    double height,
    double reflectionHeight,
    double spacing,
  ) {
    final absOffset = offset.abs();
    final translateX = offset * spacing;
    // 中央から離れるほどケースを横へ立てる（端では背表紙がよく見える）。
    // 中央付近は従来どおり 0.55 rad/枚で連続的にめくれる。
    final angleMagnitude = absOffset <= 1.0
        ? 0.55 * absOffset
        : (0.55 + 0.22 * (absOffset - 1.0)).clamp(0.0, 1.15);
    // 中央より右のケースは右辺を持ち上げて外側の背表紙を見せる。
    final angle = offset >= 0 ? angleMagnitude : -angleMagnitude;
    final scale = (1.0 - 0.1 * absOffset).clamp(0.5, 1.0);
    final opacity = (1.0 - 0.12 * absOffset).clamp(0.3, 1.0);
    final isCenter = index == widget.selectedIndex;

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0015)
        ..translateByDouble(translateX, 0.0, 0.0, 1.0)
        ..scaleByDouble(scale, scale, scale, 1.0)
        ..rotateY(angle),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            // 中央のカードはクリックで詳細画面へ、左右のカードはクリックで
            // 中央へ送る（ダブルクリックはどのカードでも即起動）。
            onTap: () {
              if (isCenter) {
                widget.onOpenDetail(game);
              } else {
                _selectIndex(index);
              }
            },
            onDoubleTap: () {
              _selectIndex(index);
              widget.onLaunch(game);
            },
            onSecondaryTapDown: (details) =>
                widget.onContextMenu(game, details.globalPosition),
            child: Hero(
              tag: gameCoverHeroTag(game.id),
              child: GameCaseWithSpine(
                model: widget.model,
                game: game,
                width: width,
                height: height,
                opacity: opacity,
                // 中央より右のケースは右側、左のケースは左側の背表紙を見せる。
                spineOnLeft: offset < 0,
              ),
            ),
          ),
          SizedBox(
            height: reflectionHeight,
            width: width,
            child: isCenter
                ? _buildReflection(game, width, height, reflectionHeight)
                : null,
          ),
        ],
      ),
    );
  }

  /// カバーの下に映り込む淡い反射。中央のカバーのみ描く。
  Widget _buildReflection(
    Game game,
    double width,
    double height,
    double reflectionHeight,
  ) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x8CFFFFFF), Color(0x00FFFFFF)],
      ).createShader(rect),
      child: SizedBox(
        width: width,
        height: reflectionHeight,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: height,
            maxHeight: height,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()..scaleByDouble(1.0, -1.0, 1.0, 1.0),
              child: Opacity(
                opacity: 0.5,
                child: GameCase(
                  model: widget.model,
                  game: game,
                  width: width,
                  height: height,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
