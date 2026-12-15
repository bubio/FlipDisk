import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/game.dart';
import '../../models/param_def.dart';
import '../dialogs/error_dialog.dart';
import '../dialogs/game_dialog.dart';
import '../shelf/game_case.dart';

/// ゲーム詳細画面を、ブラウザの上へフェードで重ねて表示する。カバー画像は Hero で
/// フローのカードから詳細画面のカバーへ連続的に拡大する（シームレスな遷移）。
Future<void> showGameDetailView({
  required BuildContext context,
  required LibraryModel model,
  required Game game,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      // 下の棚を透かして見せ、背景の霞みと重ねて遷移させる。
      opaque: false,
      barrierColor: CupertinoColors.transparent,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) =>
          GameDetailView(model: model, gameId: game.id),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
            reverseCurve: Curves.easeIn,
          ),
          child: child,
        );
      },
    ),
  );
}

/// ゲーム詳細表示画面。カバーを主役に、メタデータと起動・編集・削除の操作を
/// 1 枚の暗いパネルにまとめる。Enter で起動、Esc で棚へ戻る。
class GameDetailView extends StatefulWidget {
  const GameDetailView({super.key, required this.model, required this.gameId});

  final LibraryModel model;
  final String gameId;

  @override
  State<GameDetailView> createState() => _GameDetailViewState();
}

class _GameDetailViewState extends State<GameDetailView> {
  final FocusNode _focusNode = FocusNode();

  Game? get _game {
    for (final game in widget.model.games) {
      if (game.id == widget.gameId) return game;
    }
    return null;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _close() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _launch(Game game) async {
    final result = await widget.model.launchGame(game);
    if (!result.isSuccess && mounted) {
      await showLaunchErrorDialog(context, result);
    }
  }

  Future<void> _edit(Game game) async {
    await showGameDialog(
      context: context,
      model: widget.model,
      existingGame: game,
    );
  }

  Future<void> _delete(Game game) async {
    final deleted = await confirmAndDeleteGame(context, widget.model, game);
    if (deleted && mounted) _close();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        _close();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        final game = _game;
        if (game != null) _launch(game);
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final game = _game;
        if (game == null) {
          // 編集中に削除された場合は詳細画面を閉じて棚へ戻る。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _close();
          });
          return const SizedBox.shrink();
        }
        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildBackdrop(game),
              // パネル外の暗い部分をクリックしたら閉じる。
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: const SizedBox.expand(),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _buildTopBar(),
                    Expanded(child: _buildContent(game)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// カバー画像を画面いっぱいにぼかした背景。無い場合は暗いグラデーション。
  Widget _buildBackdrop(Game game) {
    final coverImage = game.coverImage;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (coverImage != null)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 64, sigmaY: 64),
            child: Transform.scale(
              scale: 1.25,
              child: Image.file(
                File('${widget.model.paths.coversDir.path}/$coverImage'),
                fit: BoxFit.cover,
                cacheWidth: 480,
                errorBuilder: (context, error, stackTrace) =>
                    const ColoredBox(color: Color(0xFF0B0D12)),
              ),
            ),
          )
        else
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1B2430), Color(0xFF0B0D12)],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xCC0B0D12), Color(0xE80B0D12), Color(0xF50B0D12)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    final strings = AppStrings.of(context);
    return Padding(
      // macOS では信号機（赤黄緑）と重ならないよう左に余白を確保する。
      padding: EdgeInsets.fromLTRB(Platform.isMacOS ? 84 : 20, 14, 20, 0),
      child: Row(
        children: [
          _GlassIconButton(
            icon: CupertinoIcons.back,
            semanticLabel: strings.backToLibrary,
            onPressed: _close,
          ),
        ],
      ),
    );
  }

  Widget _buildContent(Game game) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        // 最小ウィンドウ高さでもカバーと情報が収まるよう、利用可能な高さに合わせる。
        final coverHeight = wide
            ? (constraints.maxHeight - 64).clamp(240.0, 430.0)
            : 260.0;
        final coverWidth = coverHeight * 0.72;
        final coverWidget = _buildCover(game, coverWidth, coverHeight);

        if (!wide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Hero(tag: gameCoverHeroTag(game.id), child: coverWidget),
                const SizedBox(height: 24),
                _buildInfo(game, boundedHeight: false),
              ],
            ),
          );
        }
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(48, 24, 48, 40),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Hero(tag: gameCoverHeroTag(game.id), child: coverWidget),
                  const SizedBox(width: 52),
                  Flexible(
                    child: SizedBox(
                      height: coverHeight,
                      child: _buildInfo(game, boundedHeight: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCover(Game game, double width, double height) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 42,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: GestureDetector(
        onDoubleTap: () => _launch(game),
        child: GameCase(
          model: widget.model,
          game: game,
          width: width,
          height: height,
        ),
      ),
    );
  }

  Widget _buildInfo(Game game, {required bool boundedHeight}) {
    final strings = AppStrings.of(context);
    final emulator = widget.model.emulatorById(game.emulatorId);
    final release = _formatRelease(strings, game);
    final meta = [
      ?release,
      if (game.publisher != null && game.publisher!.isNotEmpty) game.publisher!,
      if (game.genre != null && game.genre!.isNotEmpty) game.genre!,
    ];

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - t)),
          child: child,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 起動ボタンはタイトルの左に置き、詳細画面からすぐ起動できるようにする。
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _DetailButton(
                label: strings.launch,
                icon: CupertinoIcons.play_fill,
                primary: true,
                onPressed: () => _launch(game),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  game.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 34,
                    height: 1.12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: CupertinoColors.white,
                  ),
                ),
              ),
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              meta.join('   ·   '),
              style: const TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
            ),
          ],
          if (emulator != null || game.params.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _buildParamChips(game, strings),
            ),
          ],
          if (game.overview != null && game.overview!.trim().isNotEmpty) ...[
            const SizedBox(height: 22),
            // 説明文は高さを制限し、長文はその領域内でスクロールさせる。
            if (boundedHeight)
              Flexible(child: _buildOverview(game))
            else
              _buildOverview(game),
          ],
          const SizedBox(height: 26),
          _buildActions(game),
          const SizedBox(height: 22),
          _buildPathLine(game),
        ],
      ),
    );
  }

  /// 説明文。最大 200px で頭打ちにし、超えた分は内部スクロールにする。
  Widget _buildOverview(Game game) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 200),
      child: SingleChildScrollView(
        primary: false,
        child: Text(
          game.overview!,
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.6,
            color: Color(0xD9FFFFFF),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildParamChips(Game game, AppStrings strings) {
    final chips = <Widget>[];
    final emulator = widget.model.emulatorById(game.emulatorId);
    if (emulator != null) {
      chips.add(
        _MetaChip(label: emulator.name, icon: CupertinoIcons.desktopcomputer),
      );
    }
    if (emulator != null) {
      for (final def in emulator.paramDefs) {
        final value = _effectiveParam(game, def);
        if (value.isEmpty) continue;
        final text = def.type == ParamType.bank ? '#$value' : value;
        chips.add(_MetaChip(label: '${def.label}  $text'));
      }
    }
    final lastPlayed = game.lastPlayedAt;
    if (lastPlayed != null) {
      chips.add(
        _MetaChip(
          label: strings.lastPlayedChip(_formatDateTime(lastPlayed)),
          icon: CupertinoIcons.clock,
        ),
      );
    }
    return chips;
  }

  String _effectiveParam(Game game, ParamDef def) {
    final value = game.params[def.key];
    if (value != null) return value;
    return def.defaultValue;
  }

  Widget _buildActions(Game game) {
    final strings = AppStrings.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _DetailButton(
          label: strings.edit,
          icon: CupertinoIcons.pencil,
          onPressed: () => _edit(game),
        ),
        _DetailButton(
          label: strings.delete,
          icon: CupertinoIcons.trash,
          destructive: true,
          onPressed: () => _delete(game),
        ),
      ],
    );
  }

  Widget _buildPathLine(Game game) {
    return Row(
      children: [
        const Icon(CupertinoIcons.doc, size: 12, color: Color(0x73FFFFFF)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            game.romPath,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Color(0x73FFFFFF)),
          ),
        ),
      ],
    );
  }

  static String? _formatRelease(AppStrings strings, Game game) {
    final year = game.releaseYear;
    if (year == null) return null;
    return strings.releaseLabel(year, game.releaseMonth);
  }

  static String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}/$month/$day $hour:$minute';
  }
}

/// 暗い背景の上で使う、すりガラス風の丸いアイコンボタン。
class _GlassIconButton extends StatefulWidget {
  const _GlassIconButton({
    required this.icon,
    required this.onPressed,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? semanticLabel;

  @override
  State<_GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<_GlassIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered
                  ? const Color(0x33FFFFFF)
                  : const Color(0x1AFFFFFF),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x2EFFFFFF), width: 0.5),
            ),
            child: Icon(widget.icon, size: 16, color: CupertinoColors.white),
          ),
        ),
      ),
    );
  }
}

/// メタデータ表示用の小さなチップ。
class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x1AFFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x24FFFFFF), width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: const Color(0xB3FFFFFF)),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xE6FFFFFF)),
          ),
        ],
      ),
    );
  }
}

/// 詳細画面用のボタン。primary は青い塗り、destructive は赤文字。
class _DetailButton extends StatefulWidget {
  const _DetailButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool primary;
  final bool destructive;

  @override
  State<_DetailButton> createState() => _DetailButtonState();
}

class _DetailButtonState extends State<_DetailButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    late final Color background;
    late final Color foreground;
    if (widget.primary) {
      background = _hovered
          ? Color.lerp(accent, CupertinoColors.black, 0.12)!
          : accent;
      foreground = CupertinoColors.white;
    } else if (widget.destructive) {
      background = _hovered ? const Color(0x26FF453A) : const Color(0x14FFFFFF);
      foreground = const Color(0xFFFF6B60);
    } else {
      background = _hovered ? const Color(0x33FFFFFF) : const Color(0x1AFFFFFF);
      foreground = CupertinoColors.white;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: widget.primary ? 22 : 16,
            vertical: widget.primary ? 10 : 9,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(9),
            border: widget.primary
                ? null
                : Border.all(color: const Color(0x2EFFFFFF), width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14, color: foreground),
                const SizedBox(width: 7),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: widget.primary
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
