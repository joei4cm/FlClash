import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/geo_identity.dart';
import 'package:fl_clash/views/strategy_lanes.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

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

  testWidgets('StrategyLanesView keeps its tip below the page title', (
    tester,
  ) async {
    const size = Size(980, 720);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = Profile.normal(label: 'Sub');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        clashConfigProvider(
          profile.id,
        ).overrideWithValue(const AsyncData(ClashConfig())),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;

    await _pumpView(tester, container, const StrategyLanesView());
    await tester.pump();

    final title = tester.getRect(
      find.text(currentAppLocalizations.strategyLanes),
    );
    final tip = tester.getRect(
      find.text(currentAppLocalizations.strategyLanesTip),
    );
    expect(tip.top, greaterThanOrEqualTo(title.bottom));
  });

  testWidgets('GeoIdentityView shows the capture mode without clipping it', (
    tester,
  ) async {
    const size = Size(980, 720);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;

    await _pumpView(tester, container, const GeoIdentityView());

    final full = currentAppLocalizations.geoIdentityCaptureModeAuto;
    final short = currentAppLocalizations.auto;
    expect(find.text(full), findsOneWidget);
    expect(find.text(short), findsOneWidget);

    final value = tester.renderObject<RenderParagraph>(find.text(short));
    expect(value.didExceedMaxLines, isFalse);
    expect(value.size.width, lessThanOrEqualTo(value.constraints.maxWidth));

    await tester.tap(find.text(currentAppLocalizations.geoIdentityCaptureMode));
    await tester.pumpAndSettle();

    final menu = find.byType(PopupMenu);
    expect(menu, findsOneWidget);
    expect(find.text(full), findsOneWidget);
    final autoItem = find.descendant(of: menu, matching: find.text(short));
    expect(autoItem, findsOneWidget);
    final autoParagraph = tester.renderObject<RenderParagraph>(autoItem);
    expect(autoParagraph.didExceedMaxLines, isFalse);
    expect(
      autoParagraph.size.width,
      lessThanOrEqualTo(autoParagraph.constraints.maxWidth),
    );
    expect(
      find.descendant(
        of: menu,
        matching: find.text(currentAppLocalizations.geoIdentityCaptureModeTun),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: menu,
        matching: find.text(
          currentAppLocalizations.geoIdentityCaptureModeSystemProxy,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: menu,
        matching: find.text(currentAppLocalizations.geoIdentityCaptureModeBoth),
      ),
      findsOneWidget,
    );
  });

  testWidgets('GeoIdentityView shows a short value for the both capture mode', (
    tester,
  ) async {
    const size = Size(980, 720);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;
    final hold = container.listen(geoIdentitySettingProvider, (_, _) {});
    addTearDown(hold.close);
    container
        .read(geoIdentitySettingProvider.notifier)
        .setCaptureMode(GeoIdentityCaptureMode.both);

    await _pumpView(tester, container, const GeoIdentityView());

    final short = currentAppLocalizations.geoIdentityCaptureModeBothValue;
    expect(find.text(short), findsOneWidget);
    expect(
      find.text(currentAppLocalizations.geoIdentityCaptureModeBoth),
      findsOneWidget,
    );
  });
}
