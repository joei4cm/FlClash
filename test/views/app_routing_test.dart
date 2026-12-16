import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/app_routing.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_database_providers.dart';

class _RecordingGlobalRules extends TestGlobalRules {
  _RecordingGlobalRules(super.initial);

  final puts = <Rule>[];
  final deletes = <int>[];

  @override
  void put(Rule rule) => puts.add(rule);

  @override
  void delAll(Iterable<int> ruleIds) => deletes.addAll(ruleIds);
}

const _process = Rule(
  id: 1,
  ruleAction: RuleAction.PROCESS_NAME,
  content: 'Cursor',
  ruleTarget: 'DIRECT',
  order: 'a',
);

const _domain = Rule(
  id: 2,
  ruleAction: RuleAction.DOMAIN,
  content: 'example.com',
  ruleTarget: 'DIRECT',
  order: 'b',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingGlobalRules rules;

  Future<void> pump(WidgetTester tester, List<Rule> initial) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    rules = _RecordingGlobalRules(initial);
    final container = ProviderContainer(
      overrides: [globalRulesProvider.overrideWith(() => rules)],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(1200, 2400));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: AppRoutingView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an empty list explains itself and keeps the tip', (
    tester,
  ) async {
    await pump(tester, const []);

    final l10n = currentAppLocalizations;
    expect(find.text(l10n.appRoutingEmpty), findsOneWidget);
    expect(find.text(l10n.appRoutingEmptyDesc), findsOneWidget);
    expect(find.text(l10n.appRoutingTip), findsOneWidget);
    expect(find.text(l10n.appRoutingRules), findsNothing);
  });

  testWidgets('lists only the process rules of the global rules', (
    tester,
  ) async {
    await pump(tester, [_process, _domain]);

    expect(find.text('Cursor'), findsOneWidget);
    expect(find.text('PROCESS-NAME → DIRECT'), findsOneWidget);
    expect(find.text('example.com'), findsNothing);
    expect(find.text(currentAppLocalizations.appRoutingEmpty), findsNothing);
  });

  testWidgets('deleting a row removes that rule', (tester) async {
    await pump(tester, [_process, _domain]);

    await tester.tap(find.byTooltip(currentAppLocalizations.delete));
    await tester.pumpAndSettle();

    expect(rules.deletes, [_process.id]);
  });

  testWidgets('adding a route saves a PROCESS-NAME rule', (tester) async {
    await pump(tester, const []);

    await tester.tap(find.byTooltip(currentAppLocalizations.appRoutingAdd));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '  firefox ');
    await tester.pump();
    await tester.tap(
      find.widgetWithText(TextButton, currentAppLocalizations.save),
    );
    await tester.pumpAndSettle();

    expect(rules.puts, hasLength(1));
    final saved = rules.puts.single;
    expect(saved.ruleAction, RuleAction.PROCESS_NAME);
    expect(saved.content, 'firefox');
    expect(saved.ruleTarget, 'DIRECT');
  });

  testWidgets('an empty process name is refused', (tester) async {
    await pump(tester, const []);

    await tester.tap(find.byTooltip(currentAppLocalizations.appRoutingAdd));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(TextButton, currentAppLocalizations.save),
    );
    await tester.pumpAndSettle();

    expect(rules.puts, isEmpty);
    expect(
      find.text(
        currentAppLocalizations.emptyTip(
          currentAppLocalizations.appRoutingProcessName,
        ),
      ),
      findsOneWidget,
    );
  });
}
