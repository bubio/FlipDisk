import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../i18n/app_strings.dart';

/// macOS 風メニューの 1 項目分。
class MacMenuItem<T> {
  const MacMenuItem({
    required this.value,
    required this.label,
    this.isDestructive = false,
    this.isChecked = false,
  });

  final T value;
  final String label;
  final bool isDestructive;
  final bool isChecked;
}

const _itemHeight = 24.0;
const _menuPadding = 4.0;

/// macOS 風のポップアップメニューを表示し、選択された値を返す。
///
/// [anchor] を渡すとその直下（収まらない場合は直上）に、[position] を渡すと
/// その座標に表示する（右クリックのコンテキストメニュー用）。
/// 項目が画面に収まらない場合はスクロールする。
Future<T?> showMacMenu<T>({
  required BuildContext context,
  required List<MacMenuItem<T>> items,
  Rect? anchor,
  Offset? position,
  double minWidth = 180,
}) async {
  if (items.isEmpty) return null;
  assert(anchor != null || position != null);

  final overlayBox =
      Overlay.of(context).context.findRenderObject() as RenderBox;
  final overlaySize = overlayBox.size;
  final maxMenuHeight = overlaySize.height - 24;

  final naturalHeight = items.length * _itemHeight + _menuPadding * 2;
  final menuHeight = math.min(naturalHeight, maxMenuHeight);
  final menuWidth = math.min(
    math.max(minWidth, anchor?.width ?? 0),
    overlaySize.width - 16,
  );

  double left = anchor?.left ?? position!.dx;
  double top;
  if (anchor != null) {
    top = anchor.bottom + 3;
    if (top + menuHeight > overlaySize.height - 12) {
      top = anchor.top - menuHeight - 3;
    }
  } else {
    top = position!.dy;
  }
  left = left.clamp(8.0, math.max(8.0, overlaySize.width - menuWidth - 8));
  top = top.clamp(12.0, math.max(12.0, overlaySize.height - menuHeight - 12));

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: AppStrings.of(context).menuBarrierLabel,
    barrierColor: const Color(0x00000000),
    transitionDuration: const Duration(milliseconds: 90),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
    pageBuilder: (dialogContext, _, _) => Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: menuWidth,
          child: _MacMenuPanel<T>(
            items: items,
            onSelected: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
      ],
    ),
  );
}

class _MacMenuPanel<T> extends StatefulWidget {
  const _MacMenuPanel({required this.items, required this.onSelected});

  final List<MacMenuItem<T>> items;
  final ValueChanged<T> onSelected;

  @override
  State<_MacMenuPanel<T>> createState() => _MacMenuPanelState<T>();
}

class _MacMenuPanelState<T> extends State<_MacMenuPanel<T>> {
  int _hoveredIndex = -1;

  @override
  Widget build(BuildContext context) {
    final background = CupertinoDynamicColor.resolve(
      CupertinoColors.systemBackground,
      context,
    );
    final border = CupertinoDynamicColor.resolve(
      CupertinoColors.separator,
      context,
    );
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height - 24,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: border, width: 0.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: _menuPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.items.length; i++)
                _buildItem(context, i, widget.items[i]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItem(BuildContext context, int index, MacMenuItem<T> item) {
    final hovered = index == _hoveredIndex;
    final accent = CupertinoDynamicColor.resolve(
      CupertinoColors.activeBlue,
      context,
    );
    final label = CupertinoDynamicColor.resolve(CupertinoColors.label, context);
    final destructive = CupertinoDynamicColor.resolve(
      CupertinoColors.systemRed,
      context,
    );
    final textColor = hovered
        ? CupertinoColors.white
        : item.isDestructive
        ? destructive
        : label;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) {
        if (_hoveredIndex == index) setState(() => _hoveredIndex = -1);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelected(item.value),
        child: Container(
          height: _itemHeight,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: hovered ? accent : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: item.isChecked
                    ? Icon(
                        CupertinoIcons.check_mark,
                        size: 11,
                        color: textColor,
                      )
                    : null,
              ),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: textColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
