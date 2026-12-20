import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _overrides = ProfileOverrides(
  tun: ProfileTun(
    mtu: 1400,
    disableIcmpForwarding: true,
    excludeInterface: ['docker0'],
  ),
  tunOverrideKeys: {
    TunOverrideKey.mtu,
    TunOverrideKey.disableIcmpForwarding,
    TunOverrideKey.excludeInterface,
  },
);

Future<YamlMap> _tunOf({
  required Map<String, dynamic> rawConfig,
  ProfileOverrides overrides = _overrides,
  bool bypassPrivateRoute = false,
  String os = 'linux',
  Tailscale tailscale = const Tailscale(),
  List<String> tailscaleKeepCidrs = const [],
}) async {
  final result = await makeRealProfileTask(
    MakeRealProfileState(
      profilesPath: '/profiles',
      profileId: 1,
      rawConfig: rawConfig,
      realPatchConfig: const PatchClashConfig(),
      overrides: overrides,
      bypassPrivateRoute: bypassPrivateRoute,
      appendSystemDns: false,
      os: os,
      proxyGroups: const [],
      rules: const [],
      addedRules: const [],
      defaultUA: 'FlClash-Test',
      tailscale: tailscale,
      tailscaleKeepCidrs: tailscaleKeepCidrs,
    ),
  );
  final config = loadYaml(result.yaml) as YamlMap;
  return config['tun'] as YamlMap;
}

void main() {
  test('adds no DNS mode, which Concord does not read', () async {
    final macos = await _tunOf(rawConfig: {}, os: 'macos');
    final picked = await _tunOf(
      rawConfig: {
        'tun': {'dns-mode': 'disabled'},
      },
      os: 'macos',
    );

    expect(macos.containsKey('dns-mode'), isFalse);
    expect(picked['dns-mode'], 'disabled');
  });

  test('writes the selected keys beside the network settings', () async {
    final tun = await _tunOf(rawConfig: {});

    expect(tun['disable-icmp-forwarding'], true);
    expect(tun['exclude-interface'], ['docker0']);
    expect(tun['mtu'], 1400);
  });

  test('replaces the same keys of the profile and keeps the rest', () async {
    final tun = await _tunOf(
      rawConfig: {
        'tun': {
          'exclude-interface': ['eth1'],
          'include-uid': [1000],
        },
      },
    );

    expect(tun['exclude-interface'], ['docker0']);
    expect(tun['include-uid'], [1000]);
  });

  test('hijacks every port 53 query over the profile unless a key is '
      'picked', () async {
    const profileHijack = {
      'tun': {
        'dns-hijack': ['198.18.0.2:53'],
      },
    };
    final tun = await _tunOf(
      rawConfig: profileHijack,
      overrides: const ProfileOverrides(),
    );
    final picked = await _tunOf(
      rawConfig: profileHijack,
      overrides: const ProfileOverrides(
        tun: ProfileTun(dnsHijack: ['tcp://any:53']),
        tunOverrideKeys: {TunOverrideKey.dnsHijack},
      ),
    );

    expect(tun['dns-hijack'], defaultDnsHijack);
    expect(picked['dns-hijack'], ['tcp://any:53']);
  });

  test(
    'excludes private ranges after the routes the profile excludes',
    () async {
      final tun = await _tunOf(
        rawConfig: {
          'tun': {
            'route-exclude-address': ['100.64.0.0/10'],
          },
        },
        overrides: const ProfileOverrides(),
        bypassPrivateRoute: true,
      );

      expect(tun['route-exclude-address'], [
        '100.64.0.0/10',
        ...privateRouteAddress,
      ]);
    },
  );

  test('keeps accepted subnet routes inside the TUN', () async {
    final tun = await _tunOf(
      rawConfig: const {},
      overrides: const ProfileOverrides(),
      bypassPrivateRoute: true,
      tailscale: const Tailscale(enable: true, acceptRoutes: true),
      tailscaleKeepCidrs: const ['192.168.10.0/24', 'fd7a:115c:a1e0::/48'],
    );
    final excluded = [
      for (final route in tun['route-exclude-address'] as YamlList)
        route.toString(),
    ];

    expect(excluded, isNot(contains('192.168.0.0/16')));
    expect(subtractCidrs(const ['192.168.10.0/24'], excluded), [
      '192.168.10.0/24',
    ]);
    expect(subtractCidrs(const ['fd7a:115c:a1e0::/48'], excluded), [
      'fd7a:115c:a1e0::/48',
    ]);
  });

  test('system Tailscale mode excludes the CGNAT ranges', () async {
    final tun = await _tunOf(
      rawConfig: const {},
      overrides: const ProfileOverrides(),
      tailscale: const Tailscale(bypassTraffic: true),
    );

    expect(tun['route-exclude-address'], tailscaleCgnatCidrs);
  });

  test('leaves the profile alone without picked keys', () async {
    final tun = await _tunOf(
      rawConfig: {
        'tun': {
          'mtu': 1500,
          'exclude-interface': ['eth1'],
        },
      },
      overrides: const ProfileOverrides(
        tun: ProfileTun(disableIcmpForwarding: true),
      ),
    );

    expect(tun['mtu'], 1500);
    expect(tun['exclude-interface'], ['eth1']);
    expect(tun.containsKey('disable-icmp-forwarding'), isFalse);
  });
}
