import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../i18n/app_strings.dart';
import 'mac_menu.dart';

/// フォームの項目ラベル。
TextStyle macFormLabelStyle(BuildContext context) => TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w500,
  color: CupertinoDynamicColor.resolve(CupertinoColors.secondaryLabel, context),
);

/// 本文・入力欄の文字スタイル。
TextStyle macBodyStyle(BuildContext context) => TextStyle(
  fontSize: 13,
  color: CupertinoDynamicColor.resolve(CupertinoColors.label, context),
);

/// 補助説明の文字スタイル。
TextStyle macCaptionStyle(BuildContext context) => TextStyle(
  fontSize: 11,
  color: CupertinoDynamicColor.resolve(CupertinoColors.secondaryLabel, context),
);

/// macOS 風のツールバー（ウィンドウ上部の帯）。
class MacToolbar extends StatelessWidget {
  const MacToolbar({
    super.key,
    required this.title,
    this.center,
    this.actions = const [],
  });

  final String title;

  /// タイトルと右側の操作の間に置くウィジェット（検索欄など）。
  final Widget? center;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      // タイトルバーを Flutter 側に取り込んでいる macOS では、信号機
      // （赤黄緑）と重ならないよう左に余白を確保する。
      padding: EdgeInsets.only(left: Platform.isMacOS ? 80 : 16, right: 16),
      decoration: BoxDecoration(
        color: CupertinoDynamicColor.resolve(
          CupertinoColors.systemBackground,
          context,
        ),
        border: Border(
          bottom: BorderSide(
            width: 0.5,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.separator,
              context,
            ),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: CupertinoDynamicColor.resolve(
                  CupertinoColors.label,
                  context,
                ),
              ),
            ),
          ),
          if (center != null) ...[center!, const SizedBox(width: 12)],
          for (final action in actions) ...[action, const SizedBox(width: 4)],
        ],
      ),
    );
  }
}

/// ツールバーに置く macOS 風の検索欄。Esc で入力をクリアする。
class MacSearchField extends StatefulWidget {
  const MacSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.width = 220,
    this.placeholder,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final double width;
  final String? placeholder;

  @override
  State<MacSearchField> createState() => _MacSearchFieldState();
}

class _MacSearchFieldState extends State<MacSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant MacSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  /// ブラウザ側の文字入力や Esc でテキストが外から変わったとき、
  /// クリアボタンの表示を追従させる。
  void _handleControllerChanged() {
    if (mounted) setState(() {});
  }

  void _clear() {
    widget.controller.clear();
    widget.onChanged('');
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        widget.controller.text.isNotEmpty) {
      _clear();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.controller.text.isEmpty;
    return Focus(
      onKeyEvent: _handleKeyEvent,
      child: SizedBox(
        width: widget.width,
        height: 24,
        child: CupertinoTextField(
          controller: widget.controller,
          onChanged: (value) {
            setState(() {});
            widget.onChanged(value);
          },
          placeholder: widget.placeholder ?? AppStrings.of(context).searchHint,
          style: macBodyStyle(context).copyWith(fontSize: 12),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          // Icon は CupertinoDynamicColor を自動で解決しないため、ここで
          // 明示的に解決する（しないとダークモードでも暗い色のままになる）。
          prefix: Padding(
            padding: const EdgeInsets.only(left: 6, right: 4),
            child: Icon(
              CupertinoIcons.search,
              size: 12,
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.secondaryLabel,
                context,
              ),
            ),
          ),
          suffix: empty
              ? null
              : GestureDetector(
                  onTap: _clear,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Icon(
                      CupertinoIcons.clear_circled_solid,
                      size: 13,
                      color: CupertinoDynamicColor.resolve(
                        CupertinoColors.secondaryLabel,
                        context,
                      ),
                    ),
                  ),
                ),
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.secondarySystemBackground,
              context,
            ),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.systemGrey3,
                context,
              ),
              width: 0.5,
            ),
          ),
        ),
      ),
    );
  }
}

/// ラベル付きのテキスト入力欄。ラベルはフィールドの上に置く（macOS の
/// フォーム風）。[controller] を渡さない場合は [initialValue] から内部で
/// コントローラを作る。
class MacTextField extends StatefulWidget {
  const MacTextField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue = '',
    this.placeholder,
    this.enabled = true,
    this.onChanged,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController? controller;
  final String initialValue;
  final String? placeholder;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool autofocus;

  @override
  State<MacTextField> createState() => _MacTextFieldState();
}

class _MacTextFieldState extends State<MacTextField> {
  TextEditingController? _internalController;

  TextEditingController get _controller =>
      widget.controller ??
      (_internalController ??= TextEditingController(
        text: widget.initialValue,
      ));

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: macFormLabelStyle(context)),
        const SizedBox(height: 3),
        CupertinoTextField(
          controller: _controller,
          enabled: enabled,
          autofocus: widget.autofocus,
          onChanged: widget.onChanged,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          keyboardType: widget.keyboardType,
          placeholder: widget.placeholder,
          placeholderStyle: TextStyle(
            fontSize: 13,
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.placeholderText,
              context,
            ),
          ),
          style: macBodyStyle(context),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(
              enabled
                  ? CupertinoColors.secondarySystemBackground
                  : CupertinoColors.systemFill,
              context,
            ),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.systemGrey3,
                context,
              ),
              width: 0.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// [MacPopupButton] の選択肢 1 つ分。
class MacPopupOption<T> {
  const MacPopupOption(this.value, this.label);

  final T value;
  final String label;
}

/// macOS のポップアップボタン（NSPopUpButton）。タップすると [showMacMenu] で
/// 選択肢一覧を出し、選択された値を [onChanged] に渡す。
class MacPopupButton<T> extends StatefulWidget {
  const MacPopupButton({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final T value;
  final List<MacPopupOption<T>> items;
  final ValueChanged<T>? onChanged;
  final bool enabled;

  @override
  State<MacPopupButton<T>> createState() => _MacPopupButtonState<T>();
}

class _MacPopupButtonState<T> extends State<MacPopupButton<T>> {
  final GlobalKey _buttonKey = GlobalKey();
  bool _hovered = false;

  bool get _enabled => widget.enabled && widget.onChanged != null;

  String get _displayLabel {
    for (final option in widget.items) {
      if (option.value == widget.value) return option.label;
    }
    return '';
  }

  Future<void> _openMenu() async {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final picked = await showMacMenu<T>(
      context: context,
      anchor: anchor,
      minWidth: anchor.width,
      items: [
        for (final option in widget.items)
          MacMenuItem(
            value: option.value,
            label: option.label,
            isChecked: option.value == widget.value,
          ),
      ],
    );
    if (picked != null) widget.onChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: macFormLabelStyle(context)),
        const SizedBox(height: 3),
        MouseRegion(
          cursor: _enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _enabled ? _openMenu : null,
            child: Container(
              key: _buttonKey,
              height: 31,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: CupertinoDynamicColor.resolve(
                  !_enabled
                      ? CupertinoColors.systemFill
                      : _hovered
                      ? CupertinoColors.systemGrey5
                      : CupertinoColors.secondarySystemBackground,
                  context,
                ),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.systemGrey3,
                    context,
                  ),
                  width: 0.5,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: macBodyStyle(context).copyWith(
                        color: CupertinoDynamicColor.resolve(
                          _enabled
                              ? CupertinoColors.label
                              : CupertinoColors.tertiaryLabel,
                          context,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 11,
                    color: CupertinoDynamicColor.resolve(
                      CupertinoColors.secondaryLabel,
                      context,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum MacButtonStyle { plain, primary, destructive }

/// macOS 風のボタン。hover で薄い塗りが付く。primary は青い既定ボタン、
/// destructive は赤文字（削除系）。
class MacButton extends StatefulWidget {
  const MacButton({
    super.key,
    required this.label,
    this.onPressed,
    this.style = MacButtonStyle.plain,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final MacButtonStyle style;
  final IconData? icon;

  @override
  State<MacButton> createState() => _MacButtonState();
}

class _MacButtonState extends State<MacButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final accent = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    final label = CupertinoDynamicColor.resolve(CupertinoColors.label, context);
    final disabled = CupertinoDynamicColor.resolve(
      CupertinoColors.tertiaryLabel,
      context,
    );
    final hoverFill = CupertinoDynamicColor.resolve(
      CupertinoColors.systemFill,
      context,
    );

    late final Color textColor;
    Color? background;
    switch (widget.style) {
      case MacButtonStyle.primary:
        textColor = enabled ? CupertinoColors.white : disabled;
        background = enabled
            ? (_hovered
                  ? Color.lerp(accent, CupertinoColors.black, 0.08)
                  : accent)
            : CupertinoDynamicColor.resolve(
                CupertinoColors.systemGrey4,
                context,
              );
      case MacButtonStyle.destructive:
        textColor = enabled
            ? CupertinoDynamicColor.resolve(CupertinoColors.systemRed, context)
            : disabled;
        background = _hovered && enabled ? hoverFill : null;
      case MacButtonStyle.plain:
        textColor = enabled ? label : disabled;
        background = _hovered && enabled ? hoverFill : null;
    }

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: widget.style == MacButtonStyle.primary ? 16 : 9,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14, color: textColor),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: widget.style == MacButtonStyle.primary
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// macOS 風のアイコンボタン（ツールバー・一覧行用）。
class MacIconButton extends StatefulWidget {
  const MacIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.semanticLabel,
    this.color,
    this.size = 16,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final Color? color;
  final double size;

  @override
  State<MacIconButton> createState() => _MacIconButtonState();
}

class _MacIconButtonState extends State<MacIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final color = CupertinoDynamicColor.resolve(
      widget.color ??
          (enabled
              ? CupertinoColors.secondaryLabel
              : CupertinoColors.tertiaryLabel),
      context,
    );
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _hovered && enabled
                  ? CupertinoDynamicColor.resolve(
                      CupertinoColors.systemFill,
                      context,
                    )
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(widget.icon, size: widget.size, color: color),
          ),
        ),
      ),
    );
  }
}

/// セクション見出し（小さめのグレー文字）。
class MacSectionLabel extends StatelessWidget {
  const MacSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: CupertinoDynamicColor.resolve(
            CupertinoColors.secondaryLabel,
            context,
          ),
        ),
      ),
    );
  }
}

/// 0.5px の区切り線。
class MacDivider extends StatelessWidget {
  const MacDivider({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: EdgeInsets.only(left: indent),
      color: CupertinoDynamicColor.resolve(CupertinoColors.separator, context),
    );
  }
}

/// ラベル + スイッチの行。
class MacSwitchRow extends StatelessWidget {
  const MacSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 16,
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.secondaryLabel,
                context,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(label, style: macBodyStyle(context))),
          CupertinoSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 一覧の 1 行（アイコン + タイトル + 補足 + 右側の操作）。hover で塗りが付く。
class MacListRow extends StatefulWidget {
  const MacListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.onTap,
    this.trailing = const [],
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;
  final List<Widget> trailing;

  @override
  State<MacListRow> createState() => _MacListRowState();
}

class _MacListRowState extends State<MacListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final subtitle = widget.subtitle;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? CupertinoDynamicColor.resolve(
                    CupertinoColors.systemFill,
                    context,
                  )
                : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 16,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.secondaryLabel,
                    context,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: macBodyStyle(context),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: macCaptionStyle(context),
                      ),
                  ],
                ),
              ),
              ...widget.trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// 進捗バー。[value] が null のときは不定（スピナー）。
class MacProgressBar extends StatelessWidget {
  const MacProgressBar({super.key, this.value});

  final double? value;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    if (value == null) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: CupertinoActivityIndicator(radius: 6),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Container(
        height: 4,
        width: double.infinity,
        color: CupertinoDynamicColor.resolve(
          CupertinoColors.systemFill,
          context,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            heightFactor: 1,
            child: ColoredBox(
              color: CupertinoDynamicColor.resolve(
                CupertinoColors.activeBlue,
                context,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
