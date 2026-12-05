import 'package:flipdisk/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('起動直後はローディングインジケータを表示する', (tester) async {
    await tester.pumpWidget(const FlipDiskApp());
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
