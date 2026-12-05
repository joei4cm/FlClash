import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/host_scaffold.dart';

void main() {
  testWidgets('renders the label', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        child: HostScaffold(
          body: Center(child: StatusChip(label: 'online')),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(StatusChip), findsOneWidget);
    expect(find.text('online'), findsOneWidget);
  });

  testWidgets('applies an accent color', (tester) async {
    const accent = Color(0xFF008000);
    await tester.pumpWidget(
      const TestApp(
        child: HostScaffold(
          body: Center(child: StatusChip(label: 'ok', accent: accent)),
        ),
      ),
    );
    await tester.pump();

    final text = tester.widget<Text>(find.text('ok'));
    expect(text.style?.color, accent);
  });
}
