import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/geo_identity.dart';
import 'package:fl_clash/views/strategy_lanes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

ProviderContainer _containerFor(WidgetTester tester) {
  const size = Size(1200, 1000);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer();
  addTearDown(container.dispose);
  globalState.container = container;
  container.read(viewSizeProvider.notifier).value = size;
  return container;
}

Future<void> _pumpView(
  WidgetTester tester,
  ProviderContainer container,
  Widget view,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(child: view),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('GeoIdentityView renders the off status by default', (
    tester,
  ) async {
    final container = _containerFor(tester);
    await _pumpView(tester, container, const GeoIdentityView());

    expect(find.byType(GeoIdentityView), findsOneWidget);
    expect(
      find.text(currentAppLocalizations.geoIdentityOffStatus),
      findsOneWidget,
    );
  });

  testWidgets('GeoIdentityView asks to start when enabled while stopped', (
    tester,
  ) async {
    final container = _containerFor(tester);
    final hold = container.listen(geoIdentitySettingProvider, (_, _) {});
    addTearDown(hold.close);
    container.read(geoIdentitySettingProvider.notifier).setEnable(true);

    await _pumpView(tester, container, const GeoIdentityView());

    expect(
      find.text(currentAppLocalizations.geoIdentityNeedStart),
      findsOneWidget,
    );
  });

  testWidgets('StrategyLanesView asks for a profile when none is selected', (
    tester,
  ) async {
    final container = _containerFor(tester);
    await _pumpView(tester, container, const StrategyLanesView());

    expect(find.byType(StrategyLanesView), findsOneWidget);
    expect(
      find.text(currentAppLocalizations.strategyLanesNeedProfile),
      findsOneWidget,
    );
  });
}
