import 'package:fl_clash/common/tailscale_android.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('FlClash VPN mode follows the VPN switch', () {
    expect(
      resolveAndroidTailscaleMode(vpnEnable: true),
      AndroidTailscaleMode.flclashVpn,
    );
    expect(
      resolveAndroidTailscaleMode(vpnEnable: false),
      AndroidTailscaleMode.tailscaleAppVpn,
    );
  });

  test('FlClash VPN mode turns the VPN and the embedded node on', () {
    final settings = androidTailscaleModeSettings(
      AndroidTailscaleMode.flclashVpn,
    );
    expect(settings.vpnEnable, isTrue);
    expect(settings.tailscaleEnable, isTrue);
  });

  test('Tailscale app mode turns the VPN and the embedded node off', () {
    final settings = androidTailscaleModeSettings(
      AndroidTailscaleMode.tailscaleAppVpn,
    );
    expect(settings.vpnEnable, isFalse);
    expect(settings.tailscaleEnable, isFalse);
  });

  test('detects the official Tailscale package id', () {
    expect(
      packagesIncludeTailscaleApp([
        const Package(
          packageName: 'com.example.other',
          label: 'Other',
          system: false,
          internet: true,
          lastUpdateTime: 0,
        ),
        const Package(
          packageName: tailscaleAndroidPackageName,
          label: 'Tailscale',
          system: false,
          internet: true,
          lastUpdateTime: 1,
        ),
      ]),
      isTrue,
    );
    expect(packagesIncludeTailscaleAppNames(const []), isFalse);
    expect(
      packagesIncludeTailscaleAppNames(const [tailscaleAndroidPackageName]),
      isTrue,
    );
  });
}
