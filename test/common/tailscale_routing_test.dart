import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('desktop mode follows the saved switches', () {
    expect(
      resolveDesktopTailscaleMode(enable: false, bypassTraffic: false),
      isNull,
    );
    expect(
      resolveDesktopTailscaleMode(enable: true, bypassTraffic: false),
      DesktopTailscaleMode.embedded,
    );
    expect(
      resolveDesktopTailscaleMode(enable: false, bypassTraffic: true),
      DesktopTailscaleMode.systemApp,
    );
    expect(desktopTailscaleModeSettings(DesktopTailscaleMode.systemApp), (
      enable: false,
      bypassTraffic: true,
    ));
  });

  test('keeps the tailnet IPv6 range and accepted subnet routes', () {
    expect(
      tailscaleRouteKeepCidrs(
        enable: true,
        bypassTraffic: false,
        acceptRoutes: true,
        subnetRoutes: const ['192.168.10.0/24', 'not-a-route'],
      ),
      ['192.168.10.0/24', 'fd7a:115c:a1e0::/48'],
    );
    expect(
      tailscaleRouteKeepCidrs(
        enable: true,
        bypassTraffic: true,
        acceptRoutes: true,
        subnetRoutes: const ['192.168.10.0/24'],
      ),
      isEmpty,
    );
  });

  test('private bypass leaves kept subnet routes out of the exclude list', () {
    final excluded = tailscaleTunRouteExcludes(
      existing: null,
      bypassPrivateRoute: true,
      bypassTailscale: false,
      keepCidrs: const ['192.168.10.0/24'],
    );

    expect(excluded, isNot(contains('192.168.0.0/16')));
    expect(subtractCidrs(const ['192.168.10.0/24'], excluded), [
      '192.168.10.0/24',
    ]);
    expect(excluded, contains('10.0.0.0/8'));
  });

  test('system Tailscale mode leaves the CGNAT ranges out of the TUN', () {
    expect(
      tailscaleTunRouteExcludes(
        existing: const ['100.64.0.0/10'],
        bypassPrivateRoute: false,
        bypassTailscale: true,
        keepCidrs: const [],
      ),
      ['100.64.0.0/10', 'fd7a:115c:a1e0::/48'],
    );
  });

  test('bypass rules and fake-ip filters are added once', () {
    final rules = applyTailscaleRules(const [
      'MATCH,DIRECT',
    ], const Tailscale(bypassTraffic: true));
    expect(rules.first, tailscaleBypassRules.first);
    expect(
      applyTailscaleRules(rules, const Tailscale(bypassTraffic: true)),
      rules,
    );

    final config = <String, dynamic>{
      'dns': {
        'fake-ip-filter': ['+.lan'],
      },
    };
    applyTailscaleDns(config, const Tailscale(enable: true));
    applyTailscaleDns(config, const Tailscale(enable: true));
    expect(config['dns']['fake-ip-filter'], [
      '+.lan',
      ...tailscaleFakeIpFilters,
    ]);
  });
}
