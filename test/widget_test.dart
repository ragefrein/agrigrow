import 'package:flutter_test/flutter_test.dart';
import 'package:agrigrow/main.dart';

void main() {
  testWidgets('AgriGrow app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const AgriGrowApp());
    expect(find.text('AgriGrow'), findsOneWidget);
  });
}
