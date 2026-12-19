import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/game.dart';
import 'game_case.dart';

/// 1 枚あたりのめくり時間（仕様書 §5.2）。
const _flipDurationPerCard = Duration(milliseconds: 150);
const _flipDurationMax = Duration(milliseconds: 900);

/// フリック（惰性）の減速率。1 になると減速しない。iScroll と同じ 0.135 を使う。
const _flingDrag = 0.135;

/// これ以上の速度で離すと惰性で流れる（枚/秒）。
const _flingStartVelocity = 1.2;

/// これ以下になったら惰性を止めて最寄りのカードへ吸着する（枚/秒）。
const _flingStopVelocity = 0.4;

/// 速度の上限（枚/秒）。速すぎるフリックで大きく飛びすぎないようにする。
const _flingMaxVelocity = 60.0;

/// ドラッグ中に効果音を鳴らす最短間隔（速いドラッグで連打しないように）。
const _flipSoundInterval = Duration(milliseconds: 90);

/// Cover Flow 型のケース表示（仕様書 §5.1）。中央に選択中ゲームを正面向きで
/// 大きく、左右に前後のパッケージを重ねて傾けて表示する。各カバーの下には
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
    with TickerProviderStateMixin {
  AudioPlayer? _flipPlayer;

  late final AnimationController _flipController;
  Animation<double> _flipAnimation = const AlwaysStoppedAnimation(0);

  /// 棚の中央位置（アニメーション中は選択インデックスへ連続的に補間される値）。
  double _animatedCenter = 0;

  /// 直近にアニメーション先として設定した選択インデックス。検索やソース切替
  /// など、ユーザーのめくり操作を介さない選択変化はアニメーションさせず即座に
  /// 反映する。
  int _lastAnimatedTarget = -1;

  /// フリックの惰性を進める Ticker と、その物理シミュレーション（枚単位）。
  late final Ticker _inertiaTicker;
  FrictionSimulation? _inertiaSimulation;

  /// ドラッグ中かどうか。ドラッグ中は中央位置を指に追従させ、選択は
  /// カードの境界を跨いだときだけ通知する。
  bool _isDragging = false;
  double _dragCenter = 0;

  /// 現在のレイアウトでのカード 1 枚分の間隔（px）。ドラッグ量を枚数へ換算する。
  double _cardSpacing = 1;

  DateTime? _lastFlipSoundAt;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(vsync: this)
      ..addListener(() {
        setState(() => _animatedCenter = _flipAnimation.value);
      });
    _inertiaTicker = createTicker(_onInertiaTick);
    final index = widget.selectedIndex;
    _animatedCenter = index < 0 ? 0 : index.toDouble();
    _lastAnimatedTarget = index;
  }

  @override
  void didUpdateWidget(covariant CaseFlowView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.selectedIndex;
    if (index < 0 || index == oldWidget.selectedIndex) return;
    // ドラッグ中は指（ポインタ）の位置を優先する。惰性・めくりアニメーション
    // 由来の変化（= 直近の目標）も自前の追従に任せる。
    if (_isDragging || index == _lastAnimatedTarget) return;
    // 矢印キーや一覧クリックは惰性より優先し、その場で目標へ吸着させる。
    if (_inertiaTicker.isActive) _stopInertia();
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
    _inertiaTicker.dispose();
    _flipController.dispose();
    _flipPlayer?.dispose();
    super.dispose();
  }

  /// 効果音は実際にめくったときだけ遅延生成する（テスト環境など、
  /// オーディオが無い環境でも起動・表示を妨げないため）。
  /// キーリピートやドラッグで連打されても、[_flipSoundInterval] より短い間隔では
  /// 鳴らさない（低レイテンシのプレイヤーに play() を連打すると止まるため）。
  Future<void> _playFlipSound() async {
    if (!widget.model.soundEnabled) return;
    final now = DateTime.now();
    final last = _lastFlipSoundAt;
    if (last != null && now.difference(last) < _flipSoundInterval) return;
    _lastFlipSoundAt = now;
    try {
      final player = _flipPlayer ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency);
      await player.play(AssetSource('sounds/flip.wav'));
    } catch (_) {
      // 効果音が再生できない環境でも操作は継続する。止まったプレイヤーを
      // 引きずらないよう、次回は作り直す。
      final broken = _flipPlayer;
      _flipPlayer = null;
      unawaited(broken?.dispose().catchError((_) {}) ?? Future<void>.value());
    }
  }

  /// ドラッグ中はカードを跨ぐたびに鳴らす（間引きは [_playFlipSound] 側）。
  void _playFlipTick() => unawaited(_playFlipSound());

  /// [target] へ現在位置から補間するめくりアニメーションを開始する（仕様書 §5.2）。
  /// 連打時はアニメーション完了を待たず現在位置から新しい目標へ追従する。
  void _animateCenterTo(int target) {
    _stopInertia();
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

  // --- ドラッグ・フリック（仕様書 §5.3） ---------------------------------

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

  /// 中央位置を [position] 枚へ更新し、カードを跨いだら選択を通知する。
  /// ドラッグ中は効果音を鳴らす（惰性中は静かに流し、停止時に 1 回鳴らす）。
  void _updateCenter(double position, {bool playTick = false}) {
    if (widget.games.isEmpty) return;
    final maxIndex = (widget.games.length - 1).toDouble();
    final center = position.clamp(0.0, maxIndex);
    final rounded = center.round();
    setState(() => _animatedCenter = center);
    if (rounded == _lastAnimatedTarget) return;
    _lastAnimatedTarget = rounded;
    if (playTick) _playFlipTick();
    widget.onSelect(rounded);
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.games.isEmpty) return;
    _stopInertia();
    _flipController.stop();
    setState(() {
      _isDragging = true;
      _dragCenter = _animatedCenter;
    });
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || _cardSpacing <= 0) return;
    // 指（マウス）の移動方向へケースを送る。左へドラッグすると次のゲーム。
    _dragCenter -= details.delta.dx / _cardSpacing;
    _updateCenter(_dragCenter, playTick: true);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final maxIndex = (widget.games.length - 1).toDouble();
    final position = _dragCenter.clamp(0.0, maxIndex);
    final velocity = _cardSpacing <= 0
        ? 0.0
        : -details.velocity.pixelsPerSecond.dx / _cardSpacing;
    // 端を越えて外向きに投げたときは惰性を出さず、その場に留める。
    final overscrolling =
        (position <= 0.0 && velocity < 0) ||
        (position >= maxIndex && velocity > 0);
    if (velocity.abs() >= _flingStartVelocity && !overscrolling) {
      _startInertia(position, velocity);
    } else {
      _settleTo(position);
    }
    setState(() {});
  }

  void _handleDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    _settleTo(_dragCenter);
    setState(() {});
  }

  void _startInertia(double position, double velocity) {
    _inertiaSimulation = FrictionSimulation(
      _flingDrag,
      position,
      velocity.clamp(-_flingMaxVelocity, _flingMaxVelocity),
    );
    _inertiaTicker.start();
  }

  void _onInertiaTick(Duration elapsed) {
    final simulation = _inertiaSimulation;
    if (simulation == null) return;
    if (widget.games.isEmpty) {
      _stopInertia();
      return;
    }
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final maxIndex = (widget.games.length - 1).toDouble();
    final position = simulation.x(seconds);
    final velocity = simulation.dx(seconds);
    if (position <= 0.0 ||
        position >= maxIndex ||
        velocity.abs() < _flingStopVelocity) {
      _stopInertia();
      _settleTo(position.clamp(0.0, maxIndex));
      return;
    }
    _updateCenter(position);
  }

  void _stopInertia() {
    _inertiaSimulation = null;
    if (_inertiaTicker.isActive) _inertiaTicker.stop();
  }

  /// ドラッグ／惰性の終了位置から最寄りのカードへ吸着させ、選択を確定する。
  void _settleTo(double position) {
    if (widget.games.isEmpty) return;
    final target = position.round().clamp(0, widget.games.length - 1);
    _animateCenterTo(target);
    if (target != widget.selectedIndex) widget.onSelect(target);
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.games;
    final selectedIndex = widget.selectedIndex;

    // ソート・検索・ソース切替など、ユーザーのめくり操作を介さない選択変化は
    // アニメーションさせず即座に位置を合わせる。ドラッグ・惰性中は触らない。
    if (!_isDragging &&
        !_inertiaTicker.isActive &&
        selectedIndex >= 0 &&
        selectedIndex != _lastAnimatedTarget) {
      _animatedCenter = selectedIndex.toDouble();
      _lastAnimatedTarget = selectedIndex;
    }

    if (games.isEmpty || selectedIndex < 0) {
      return Center(
        child: Text(
          AppStrings.of(context).noMatchingGames,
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

    final selectedGame = games[selectedIndex];
    final selectedEmulatorName =
        widget.model.emulatorById(selectedGame.emulatorId)?.name ?? '';

    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // タイトルとエミュレータ名の 2 行分を下に確保し、残りをカバーと反射に使う。
          const titleArea = 48.0;
          final available = (constraints.maxHeight - titleArea - 8).clamp(
            90.0,
            400.0,
          );
          final cardHeight = (available / 1.35).clamp(110.0, 280.0);
          final cardWidth = cardHeight * 0.72;
          final spacing = cardWidth * 0.55;
          final reflectionHeight = cardHeight * 0.35;
          _cardSpacing = spacing <= 0 ? 1 : spacing;

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: MouseRegion(
                    cursor: _isDragging
                        ? SystemMouseCursors.grabbing
                        : SystemMouseCursors.grab,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // スロップぶんの遅れを出さず、押した位置から 1:1 で追従させる。
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: _handleDragStart,
                      onHorizontalDragUpdate: _handleDragUpdate,
                      onHorizontalDragEnd: _handleDragEnd,
                      onHorizontalDragCancel: _handleDragCancel,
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
                ),
              ),
              SizedBox(
                height: titleArea,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          selectedGame.title,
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
                        if (selectedEmulatorName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            selectedEmulatorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: CupertinoDynamicColor.resolve(
                                CupertinoColors.secondaryLabel,
                                context,
                              ),
                            ),
                          ),
                        ],
                      ],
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
                // 正面を向いたケースは厚みが見えないため背表紙を描かない。
                showSpine: absOffset > 0.02,
              ),
            ),
          ),
          SizedBox(
            height: reflectionHeight,
            width: width,
            child: _buildReflection(
              game,
              width,
              height,
              reflectionHeight,
              opacity,
            ),
          ),
        ],
      ),
    );
  }

  /// カバーの下に映り込む淡い反射。奥のカードほど淡くなる（カード本体の
  /// 不透明度に合わせる）。
  Widget _buildReflection(
    Game game,
    double width,
    double height,
    double reflectionHeight,
    double opacity,
  ) {
    // 淡さ（従来の Opacity 0.5）はシェーダーのアルファへ畳み込み、
    // 反射 1 枚あたりの合成レイヤーを ShaderMask の 1 枚だけにする。
    final topAlpha = (0x8C * 0.5 * opacity).round().clamp(0, 0xFF);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.fromARGB(topAlpha, 0xFF, 0xFF, 0xFF),
          const Color(0x00FFFFFF),
        ],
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
    );
  }
}
