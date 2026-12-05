import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('renders label with and without accent', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        child: Column(
          children: [
            StatusChip(label: 'idle'),
            StatusChip(label: 'ok', accent: Color(0xFF2E7D32)),
          ],
        ),
      ),
    );

    expect(find.text('idle'), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);
    expect(find.byType(StatusChip), findsNWidgets(2));
  });
}
