import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/auto_select_sticky.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/core_mocks.dart';
import '../helpers/test_profiles.dart';

const _testUrl = 'http://delay.test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CoreMocks mocks;

  setUpAll(() => loadAppLocalizations(const Locale('en')));

  setUp(() {
    mocks = coreMocks();
    AutoSelectSticky.debugResetCooldown();
    when(
      () => mocks.api.selectProxy(any(), any()),
    ).thenAnswer((_) async => (changed: true, seq: 1));
    when(mocks.api.closeConnections).thenAnswer((_) async {});
    when(mocks.api.resetNetwork).thenAnswer((_) async {});
  });

  ProviderContainer buildContainer({
    bool sticky = true,
    Map<String, String> byGroup = const {'1::Auto': 'US'},
    Map<String, String> selectedMap = const {},
    Map<String, int> delays = const {},
  }) {
    final container = ProviderContainer(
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
      ],
    );
    addTearDown(container.dispose);
    container.listen(appSettingProvider, (_, _) {});
    container.read(appSettingProvider.notifier).value = AppSettingProps(
      autoSelectStickyGeo: sticky,
      autoSelectStickyGeoByGroup: byGroup,
    );
    container.listen(patchClashConfigProvider, (_, _) {});
    container.read(patchClashConfigProvider.notifier).value =
        const PatchClashConfig(testUrl: _testUrl);
    for (final entry in delays.entries) {
      container
          .read(delayDataSourceProvider.notifier)
          .setDelay(Delay(name: entry.key, url: _testUrl, value: entry.value));
    }
    container
        .read(proxyWorkerProvider)
        .apply(
          const ProxiesReset(
            ProxyGroupsDto(
              order: ['Auto'],
              groups: [
                GroupInfo(
                  name: 'Auto',
                  type: 'URLTest',
                  now: 'HK-01',
                  all: ['HK-01', 'US-01', 'US-02'],
                  testUrl: '',
                  hidden: false,
                  icon: '',
                  emptyFallback: '',
                ),
              ],
              nodes: [
                NodeInfo(name: 'HK-01', type: 'ss'),
                NodeInfo(name: 'US-01', type: 'ss'),
                NodeInfo(name: 'US-02', type: 'ss'),
              ],
            ),
          ),
        );
    return container;
  }

  Future<void> refresh(ProviderContainer container) =>
      container.read(proxiesActionProvider.notifier).updateGroups();

  group('enforce', () {
    test('fails over to the fastest node of the preferred region', () async {
      final container = buildContainer(
        delays: {'HK-01': -1, 'US-01': 120, 'US-02': 80},
      );

      await refresh(container);

      verify(() => mocks.api.selectProxy('Auto', 'US-02')).called(1);
      verifyNever(mocks.api.closeConnections);
      verify(mocks.api.resetNetwork).called(1);
      expect(container.read(currentProfileProvider)?.selectedMap, isEmpty);
    });

    test('stays put while the current node answers', () async {
      final container = buildContainer(
        delays: {'HK-01': 40, 'US-01': 120, 'US-02': 80},
      );

      await refresh(container);

      verifyNever(() => mocks.api.selectProxy(any(), any()));
    });

    test('does nothing while the setting is off', () async {
      final container = buildContainer(
        sticky: false,
        delays: {'HK-01': -1, 'US-02': 80},
      );

      await refresh(container);

      verifyNever(() => mocks.api.selectProxy(any(), any()));
    });

    test('leaves a group the user pinned a node in', () async {
      final container = buildContainer(
        selectedMap: {'Auto': 'HK-01'},
        delays: {'HK-01': -1, 'US-02': 80},
      );

      await refresh(container);

      verifyNever(() => mocks.api.selectProxy(any(), any()));
    });

    test('leaves a group with no preferred region', () async {
      final container = buildContainer(
        byGroup: const {},
        delays: {'HK-01': -1, 'US-02': 80},
      );

      await refresh(container);

      verifyNever(() => mocks.api.selectProxy(any(), any()));
    });

    test('waits out the cooldown after a switch', () async {
      final container = buildContainer(
        delays: {'HK-01': -1, 'US-01': 120, 'US-02': 80},
      );

      await refresh(container);
      await refresh(container);

      verify(() => mocks.api.selectProxy('Auto', 'US-02')).called(1);
    });
  });
}
