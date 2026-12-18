import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

const tailscaleAndroidPackageName = 'com.tailscale.ipn';

enum AndroidTailscaleMode { flclashVpn, tailscaleAppVpn }

AndroidTailscaleMode resolveAndroidTailscaleMode({required bool vpnEnable}) {
  return vpnEnable
      ? AndroidTailscaleMode.flclashVpn
      : AndroidTailscaleMode.tailscaleAppVpn;
}

({bool vpnEnable, bool tailscaleEnable}) androidTailscaleModeSettings(
  AndroidTailscaleMode mode,
) {
  return switch (mode) {
    AndroidTailscaleMode.flclashVpn => (vpnEnable: true, tailscaleEnable: true),
    AndroidTailscaleMode.tailscaleAppVpn => (
      vpnEnable: false,
      tailscaleEnable: false,
    ),
  };
}

bool packagesIncludeTailscaleApp(Iterable<Package> packages) {
  for (final package in packages) {
    if (package.packageName == tailscaleAndroidPackageName) {
      return true;
    }
  }
  return false;
}

@visibleForTesting
bool packagesIncludeTailscaleAppNames(Iterable<String> packageNames) {
  return packageNames.contains(tailscaleAndroidPackageName);
}
