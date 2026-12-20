import 'package:fl_clash/common/cidr.dart';
import 'package:fl_clash/models/models.dart';

const tailscaleCgnatCidrs = ['100.64.0.0/10', 'fd7a:115c:a1e0::/48'];

const tailscaleFakeIpFilters = [
  '+.tailscale.com',
  '+.tailscale.io',
  '+.ts.net',
];

const tailscaleBypassRules = [
  'IP-CIDR,100.64.0.0/10,DIRECT,no-resolve',
  'IP-CIDR6,fd7a:115c:a1e0::/48,DIRECT,no-resolve',
  'PROCESS-NAME,tailscaled,DIRECT',
  'PROCESS-NAME,tailscaled.exe,DIRECT',
  'PROCESS-NAME,tailscale,DIRECT',
  'PROCESS-NAME,tailscale.exe,DIRECT',
  'DOMAIN-SUFFIX,tailscale.com,DIRECT',
  'DOMAIN-SUFFIX,tailscale.io,DIRECT',
  'DOMAIN-SUFFIX,ts.net,DIRECT',
];

enum DesktopTailscaleMode { embedded, systemApp }

DesktopTailscaleMode? resolveDesktopTailscaleMode({
  required bool enable,
  required bool bypassTraffic,
}) {
  if (bypassTraffic) {
    return DesktopTailscaleMode.systemApp;
  }
  if (enable) {
    return DesktopTailscaleMode.embedded;
  }
  return null;
}

({bool enable, bool bypassTraffic}) desktopTailscaleModeSettings(
  DesktopTailscaleMode mode,
) {
  return switch (mode) {
    DesktopTailscaleMode.embedded => (enable: true, bypassTraffic: false),
    DesktopTailscaleMode.systemApp => (enable: false, bypassTraffic: true),
  };
}

List<String> tailscaleRouteKeepCidrs({
  required bool enable,
  required bool bypassTraffic,
  required bool acceptRoutes,
  required Iterable<String> subnetRoutes,
}) {
  if (!enable || bypassTraffic) {
    return const [];
  }
  final keep = <String>{tailscaleCgnatCidrs[1]};
  if (acceptRoutes) {
    for (final route in subnetRoutes) {
      if (isCidr(route)) {
        keep.add(route);
      }
    }
  }
  return keep.toList()..sort();
}

List<String> tailscaleTunRouteExcludes({
  required Object? existing,
  required bool bypassPrivateRoute,
  required bool bypassTailscale,
  required List<String> keepCidrs,
}) {
  final excluded = <String>[];
  void add(String route) {
    if (!excluded.contains(route)) {
      excluded.add(route);
    }
  }

  if (existing is List) {
    for (final route in existing) {
      add(route.toString());
    }
  }
  if (bypassPrivateRoute) {
    final private = keepCidrs.isEmpty
        ? privateRouteAddress
        : subtractCidrs(privateRouteAddress, keepCidrs);
    private.forEach(add);
  }
  if (bypassTailscale) {
    tailscaleCgnatCidrs.forEach(add);
  }
  return excluded;
}

void applyTailscaleTunExcludes(
  Map<dynamic, dynamic> tun,
  MakeRealProfileState data,
) {
  if (!data.bypassPrivateRoute && !data.tailscale.bypassTraffic) {
    return;
  }
  tun['route-exclude-address'] = tailscaleTunRouteExcludes(
    existing: tun['route-exclude-address'],
    bypassPrivateRoute: data.bypassPrivateRoute,
    bypassTailscale: data.tailscale.bypassTraffic,
    keepCidrs: data.tailscaleKeepCidrs,
  );
}

void applyTailscaleDns(Map<dynamic, dynamic> rawConfig, Tailscale tailscale) {
  if (!tailscale.enable && !tailscale.bypassTraffic) {
    return;
  }
  final dns = rawConfig['dns'];
  if (dns is! Map) {
    return;
  }
  final current = <String>[
    if (dns['fake-ip-filter'] case final List filters)
      for (final filter in filters) filter.toString(),
  ];
  dns['fake-ip-filter'] = [
    ...current,
    for (final filter in tailscaleFakeIpFilters)
      if (!current.contains(filter)) filter,
  ];
}

List<String> applyTailscaleRules(List<String> rules, Tailscale tailscale) {
  if (!tailscale.bypassTraffic) {
    return rules;
  }
  return [
    for (final rule in tailscaleBypassRules)
      if (!rules.contains(rule)) rule,
    ...rules,
  ];
}
