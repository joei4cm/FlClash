import 'package:fl_clash/common/proxy_geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('proxyGeoRegionOrder stays unique and includes US', () {
    expect(proxyGeoRegionOrder, contains('US'));
    expect(proxyGeoRegionOrder.toSet().length, proxyGeoRegionOrder.length);
  });

  test('AutoSelectDecision keeps proxy and reason', () {
    const decision = AutoSelectDecision(proxyName: 'US-1', reason: 'sticky');
    expect(decision.proxyName, 'US-1');
    expect(decision.reason, 'sticky');
  });

  test('proxyGeoRegionOrder stays unique and includes US', () {
    expect(proxyGeoRegionOrder, contains('US'));
    expect(proxyGeoRegionOrder.toSet().length, proxyGeoRegionOrder.length);
  });

  test('AutoSelectDecision keeps proxy and reason', () {
    const decision = AutoSelectDecision(proxyName: 'US-1', reason: 'sticky');
    expect(decision.proxyName, 'US-1');
    expect(decision.reason, 'sticky');
  });
  test('inferProxyGeoRegion detects common tags', () {
    expect(inferProxyGeoRegion('US-AWS-01'), 'US');
    expect(inferProxyGeoRegion('US01'), 'US');
    expect(inferProxyGeoRegion('USA02'), 'US');
    expect(inferProxyGeoRegion('美国 IEPL'), 'US');
    expect(inferProxyGeoRegion('专线US03'), 'US');
    expect(inferProxyGeoRegion('香港 IPLC'), 'HK');
    expect(inferProxyGeoRegion('HKG1'), 'HK');
    expect(inferProxyGeoRegion('Tokyo Premium'), 'JP');
    expect(inferProxyGeoRegion('Random Node'), isNull);
    expect(inferProxyGeoRegion('PLUS'), isNull);
    expect(inferProxyGeoRegion('BUS'), isNull);
  });

  test('inferProxyGeoRegion keeps short codes from eating English words', () {
    expect(inferProxyGeoRegion('MAIN'), isNull);
    expect(inferProxyGeoRegion('GRID'), isNull);
    expect(inferProxyGeoRegion('IN01'), 'IN');
    expect(inferProxyGeoRegion('伦敦专线'), 'GB');
  });

  test('resolvePreferredStickyGeo uses configured then geo-identity US', () {
    expect(
      resolvePreferredStickyGeo(configuredGeo: 'JP', geoIdentityEnabled: true),
      'JP',
    );
    expect(
      resolvePreferredStickyGeo(configuredGeo: null, geoIdentityEnabled: true),
      'US',
    );
    expect(
      resolvePreferredStickyGeo(configuredGeo: null, geoIdentityEnabled: false),
      isNull,
    );
  });

  test('resolveAutoSelectStickyGeo prefers geo identity US for display', () {
    expect(
      resolveAutoSelectStickyGeo(
        configuredGeo: null,
        geoIdentityEnabled: true,
        proxyName: 'HK-01',
      ),
      'US',
    );
  });

  test('pickBestHealthyProxyInGeo ignores untested and out-of-geo nodes', () {
    final best = pickBestHealthyProxyInGeo(
      proxyNames: const ['HK-01', 'US-Slow', 'US-Fast', 'US-Dead'],
      preferredGeo: 'US',
      testUrl: 'https://www.gstatic.com/generate_204',
      delayMap: {
        'https://www.gstatic.com/generate_204': {
          'HK-01': 20,
          'US-Slow': 200,
          'US-Fast': 50,
          'US-Dead': -1,
        },
      },
    );
    expect(best, 'US-Fast');
  });

  test('groupProxyNamesByGeo and geosPresentIn order chips', () {
    final names = ['US-A', 'HK-1', 'Random', 'JP-1', 'US-B'];
    expect(groupProxyNamesByGeo(names), {
      'US': ['US-A', 'US-B'],
      'HK': ['HK-1'],
      'JP': ['JP-1'],
    });
    expect(geosPresentIn(names), ['HK', 'JP', 'US']);
  });

  test('stickyGeoStorageKey is profile-scoped with legacy fallback', () {
    expect(stickyGeoStorageKey(profileId: 3, groupName: 'AUTO'), '3::AUTO');
    expect(
      stickyGeoForGroup(
        {'AUTO': 'HK', '3::AUTO': 'JP'},
        profileId: 3,
        groupName: 'AUTO',
      ),
      'JP',
    );
    expect(
      stickyGeoForGroup({'AUTO': 'HK'}, profileId: 3, groupName: 'AUTO'),
      'HK',
    );
  });

  group('decideGeoPickSwitch', () {
    test('switches to best healthy node in picked geo', () {
      final decision = decideGeoPickSwitch(
        currentName: 'HK-01',
        preferredGeo: 'US',
        bestHealthyInPreferredGeo: 'US-01',
      );
      expect(decision?.proxyName, 'US-01');
      expect(decision?.reason, 'user_picked_US');
    });

    test('skips when already on best healthy node', () {
      expect(
        decideGeoPickSwitch(
          currentName: 'US-01',
          preferredGeo: 'US',
          bestHealthyInPreferredGeo: 'US-01',
        ),
        isNull,
      );
    });

    test('skips when picked geo has no healthy node', () {
      expect(
        decideGeoPickSwitch(
          currentName: 'HK-01',
          preferredGeo: 'US',
          bestHealthyInPreferredGeo: null,
        ),
        isNull,
      );
    });
  });

  group('decideAutoSelectSwitch', () {
    final now = DateTime.utc(2026, 8, 29, 6);

    test('does not switch healthy current node even outside preferred geo', () {
      expect(
        decideAutoSelectSwitch(
          currentName: 'HK-01',
          userOverride: null,
          preferredGeo: 'US',
          currentHealthy: true,
          bestHealthyInPreferredGeo: 'US-01',
          now: now,
        ),
        isNull,
      );
    });

    test('respects user override', () {
      expect(
        decideAutoSelectSwitch(
          currentName: 'HK-01',
          userOverride: 'HK-01',
          preferredGeo: 'US',
          currentHealthy: false,
          bestHealthyInPreferredGeo: 'US-01',
          now: now,
        ),
        isNull,
      );
    });

    test('switches unhealthy current to healthy preferred-geo node', () {
      final decision = decideAutoSelectSwitch(
        currentName: 'HK-01',
        userOverride: null,
        preferredGeo: 'US',
        currentHealthy: false,
        bestHealthyInPreferredGeo: 'US-01',
        now: now,
      );
      expect(decision?.proxyName, 'US-01');
    });

    test('honors cooldown after a recent switch', () {
      expect(
        decideAutoSelectSwitch(
          currentName: 'HK-01',
          userOverride: null,
          preferredGeo: 'US',
          currentHealthy: false,
          bestHealthyInPreferredGeo: 'US-01',
          now: now,
          lastSwitchAt: now.subtract(const Duration(seconds: 10)),
        ),
        isNull,
      );
    });

    test('does not fall back when preferred geo has no healthy node', () {
      expect(
        decideAutoSelectSwitch(
          currentName: 'HK-01',
          userOverride: null,
          preferredGeo: 'US',
          currentHealthy: false,
          bestHealthyInPreferredGeo: null,
          now: now,
        ),
        isNull,
      );
    });
  });
}
