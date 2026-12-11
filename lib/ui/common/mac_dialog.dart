import 'package:cupertino_ui/cupertino_ui.dart';

import 'mac_controls.dart';

/// macOS 風のモーダルダイアログを表示する。
Future<T?> showMacDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showCupertinoDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: builder,
  );
}

/// macOS 風のダイアログパネル。タイトル・本文・右下のボタン列で構成する。
/// 本文は高さが足りなければスクロールできるよう、呼び出し側で
/// `SingleChildScrollView` 等を渡すこと。
class MacDialog extends StatelessWidget {
  const MacDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.width,
    this.maxHeightFactor = 0.85,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double? width;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final background = CupertinoDynamicColor.resolve(
      CupertinoColors.systemBackground,
      context,
    );
    final separator = CupertinoDynamicColor.resolve(
      CupertinoColors.separator,
      context,
    );
    return Center(
      child: Container(
        width: width,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: separator, width: 0.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 32,
              offset: Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.label,
                    context,
                  ),
                ),
              ),
            ),
            const MacDivider(),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: child,
              ),
            ),
            if (actions.isNotEmpty) ...[
              const MacDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(children: actions),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
