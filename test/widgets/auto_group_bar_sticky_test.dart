import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/auto_select_sticky.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/proxies/auto_group_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/core_mocks.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _group = Group(
  name: 'Auto',
  type: GroupType.URLTest,
  now: 'HK-01',
  all: [
    Proxy(name: 'HK-01', type: 'Shadowsocks'),
    Proxy(name: 'US-01', type: 'Shadowsocks'),
    Proxy(name: 'US-02', type: 'Shadowsocks'),
    Proxy(name: 'JP-Tokyo', type: 'Shadowsocks'),
  ],
);

void main() {
  late CoreMocks mocks;
  late ProviderContainer container;

  setUp(() {
    mocks = coreMocks();
    AutoSelectSticky.debugResetCooldown();
    when(
      () => mocks.api.selectProxy(any(), any()),
    ).thenAnswer((_) async => (changed: true, seq: 1));
    when(mocks.api.closeConnections).thenAnswer((_) async {});
    when(mocks.api.resetNetwork).thenAnswer((_) async {});
  });

  Future<void> pumpBar(
    WidgetTester tester, {
    Map<String, String> selectedMap = const {},
    Map<String, String> stickyByGroup = const {},
  }) async {
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(mocks.controller),
        profilesProvider.overrideWith(
          () => TestProfiles([
            Profile(
              id: 1,
              autoUpdateDuration: Duration.zero,
              selectedMap: selectedMap,
            ),
          ]),
        ),
        currentProfileIdProvider.overrideWithBuild((_, _) => 1),
        appSettingProvider.overrideWithBuild(
          (_, _) => AppSettingProps(
            autoSelectStickyGeo: true,
            autoSelectStickyGeoByGroup: stickyByGroup,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(groupsProvider.notifier).value = [_group];

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          child: HostScaffold(body: AutoGroupBar(group: _group)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('AutoGroupBar shows region chips from node names', (
    tester,
  ) async {
    await pumpBar(tester);

    final l10n = currentAppLocalizations;
    expect(find.text(l10n.autoGroupPickRegion), findsOneWidget);
    expect(find.text(l10n.autoGroupRegionNodes('HK', 1)), findsOneWidget);
    expect(find.text(l10n.autoGroupRegionNodes('JP', 1)), findsOneWidget);
    expect(find.text(l10n.autoGroupRegionNodes('US', 2)), findsOneWidget);
    expect(find.text(l10n.autoGroupStickyRegion('HK')), findsOneWidget);
  });

  testWidgets('a stored region wins over the region of the current node', (
    tester,
  ) async {
    await pumpBar(tester, stickyByGroup: {'1::Auto': 'JP'});

    expect(
      find.text(currentAppLocalizations.autoGroupStickyRegion('JP')),
      findsOneWidget,
    );
  });

  testWidgets('tapping a region tests its nodes and moves to the fastest', (
    tester,
  ) async {
    const delays = {'US-01': 120, 'US-02': 60};
    when(
      () => mocks.api.testDelay(
        any(),
        url: any(named: 'url'),
        timeout: any(named: 'timeout'),
        abort: any(named: 'abort'),
      ),
    ).thenAnswer((invocation) async {
      final name = invocation.positionalArguments[0] as String;
      return DelayResult(
        name: name,
        url: invocation.namedArguments[#url] as String,
        value: delays[name] ?? -1,
      );
    });
    await pumpBar(tester);

    await tester.tap(
      find.text(currentAppLocalizations.autoGroupRegionNodes('US', 2)),
    );
    await tester.pumpAndSettle();

    verify(
      () => mocks.api.testDelay(
        'US-01',
        url: any(named: 'url'),
        timeout: any(named: 'timeout'),
        abort: any(named: 'abort'),
      ),
    ).called(1);
    verifyNever(
      () => mocks.api.testDelay(
        'HK-01',
        url: any(named: 'url'),
        timeout: any(named: 'timeout'),
        abort: any(named: 'abort'),
      ),
    );
    verify(() => mocks.api.selectProxy('Auto', 'US-02')).called(1);
    verifyNever(mocks.api.closeConnections);
    final setting = container.read(appSettingProvider);
    expect(setting.autoSelectStickyGeoByGroup, {'1::Auto': 'US'});
    expect(setting.autoSelectStickyGeo, isTrue);
    expect(container.read(currentProfileProvider)?.selectedMap, isEmpty);
    debouncer.cancel(FunctionTag.updateGroups);
  });

  testWidgets('restoring auto forgets the region and the pinned node', (
    tester,
  ) async {
    await pumpBar(
      tester,
      selectedMap: {'Auto': 'US-01'},
      stickyByGroup: {'1::Auto': 'US'},
    );

    await tester.tap(find.text(currentAppLocalizations.restoreAutoSelect));
    await tester.pumpAndSettle();

    verify(() => mocks.api.selectProxy('Auto', '')).called(1);
    expect(
      container.read(appSettingProvider).autoSelectStickyGeoByGroup,
      isEmpty,
    );
    expect(container.read(currentProfileProvider)?.selectedMap, {'Auto': ''});
    debouncer.cancel(FunctionTag.updateGroups);
  });
}
