import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GeoIdentityView extends ConsumerStatefulWidget {
  const GeoIdentityView({super.key});

  @override
  ConsumerState<GeoIdentityView> createState() => _GeoIdentityViewState();
}

class _GeoIdentityViewState extends ConsumerState<GeoIdentityView> {
  bool _busy = false;
  String? _statusMessage;
  GeoIdentityNetworkReport? _report;
  CancelToken? _cancelToken;
  String? _timezoneNote;
  bool _copiedProxyExports = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(isStartProvider, (prev, next) {
      if (!mounted) {
        return;
      }
      final enabled = ref.read(geoIdentitySettingProvider).enable;
      if (!enabled) {
        return;
      }
      if (prev != true && next == true) {
        _validateNetwork(quiet: true);
      } else if (next == false) {
        setState(() {
          _report = null;
          _statusMessage = context.appLocalizations.geoIdentityNeedStart;
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final enabled = ref.read(geoIdentitySettingProvider).enable;
      if (enabled && ref.read(isStartProvider)) {
        _validateNetwork(quiet: true);
      } else if (enabled && mounted) {
        setState(() {
          _statusMessage = context.appLocalizations.geoIdentityNeedStart;
        });
      }
    });
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  String _localizeCheckError(String raw) {
    final l10n = context.appLocalizations;
    if (raw == 'cancelled' || raw.toLowerCase().contains('cancel')) {
      return l10n.geoIdentityCheckCancelled;
    }
    return l10n.geoIdentityCheckFailed;
  }

  String _messageForReport(GeoIdentityNetworkReport report) {
    final l10n = context.appLocalizations;
    if (report.isProtected) {
      return l10n.geoIdentityNetworkGood;
    }
    if (!report.looksUsExit) {
      return l10n.geoIdentityNetworkBad;
    }
    return l10n.geoIdentityNetworkExposed;
  }

  Future<void> _copyTerminalProxyExports({bool notify = true}) async {
    final mixedPort = ref.read(
      patchClashConfigProvider.select((state) => state.mixedPort),
    );
    final text = system.isWindows
        ? GeoIdentityHost.buildTerminalProxyExportsPowerShell(
            mixedPort: mixedPort,
          )
        : GeoIdentityHost.buildTerminalProxyExports(mixedPort: mixedPort);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    setState(() => _copiedProxyExports = true);
    if (notify) {
      dialogs.showBanner(context.appLocalizations.copySuccess);
    }
  }

  Future<void> _awaitCaptureReady() async {
    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(deadline)) {
      if (!mounted) {
        return;
      }
      if (!ref.read(isStartProvider)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        continue;
      }
      if (system.isDesktop) {
        final systemProxy = ref.read(networkSettingProvider).systemProxy;
        final tunReady =
            ref.read(patchClashConfigProvider).tun.enable &&
            ref.read(tunAuthorizationStateProvider) is TunGrant;
        if (systemProxy || tunReady) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          return;
        }
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<GeoIdentityNetworkReport?> _validateNetwork({
    bool quiet = false,
  }) async {
    final l10n = context.appLocalizations;
    if (!ref.read(isStartProvider)) {
      if (mounted) {
        setState(() {
          _report = null;
          _statusMessage = l10n.geoIdentityNeedStart;
          if (!quiet) {
            _busy = false;
          }
        });
      }
      return null;
    }
    final props = ref.read(geoIdentitySettingProvider);
    _cancelToken?.cancel();
    _cancelToken = CancelToken();
    if (mounted) {
      setState(() {
        _busy = true;
        _statusMessage = l10n.geoIdentitySetupVerifying;
      });
    }
    final result = await request.checkGeoIdentity(
      acceptLanguage: props.useUsAcceptLanguage
          ? geoIdentityUsAcceptLanguage
          : null,
      cancelToken: _cancelToken,
    );
    if (!mounted) {
      return null;
    }
    if (result.isError || result.data == null) {
      setState(() {
        _busy = false;
        _report = null;
        _statusMessage = result.isError
            ? _localizeCheckError(result.message)
            : l10n.geoIdentityCheckFailed;
      });
      return null;
    }
    final report = result.data!;
    setState(() {
      _busy = false;
      _report = report;
      _statusMessage = _messageForReport(report);
    });
    return report;
  }

  Future<void> _applySuggestedOsTimezone({bool notify = false}) async {
    if (system.isAndroid) {
      return;
    }
    final l10n = context.appLocalizations;
    final target = _report?.timezone?.trim();
    if (target == null || target.isEmpty) {
      if (notify && mounted) {
        dialogs.showBanner(l10n.geoIdentityTimezoneMissing);
      }
      return;
    }
    if (!GeoIdentityHost.isAllowedElevatedTimezone(target)) {
      if (notify && mounted) {
        dialogs.showBanner(l10n.geoIdentityTimezoneAlignFailed(target));
      }
      return;
    }
    setState(() => _busy = true);
    final previous =
        await GeoIdentityHost.readOsTimezoneId() ??
        ref.read(geoIdentitySettingProvider).previousOsTimezone;
    final error = await GeoIdentityHost.setOsTimezone(target);
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _timezoneNote = error;
    });
    if (error != null) {
      if (notify) {
        dialogs.showBanner(l10n.geoIdentityTimezoneAlignFailed(error));
      }
      return;
    }
    ref
        .read(geoIdentitySettingProvider.notifier)
        .setTimezoneHistory(
          previousOsTimezone: previous,
          appliedOsTimezone: target,
        );
    if (notify) {
      dialogs.showBanner(l10n.geoIdentityTimezoneRestored(target));
    }
  }

  Future<void> _restoreOsTimezoneIfNeeded({bool notify = false}) async {
    if (system.isAndroid) {
      return;
    }
    final previous = ref.read(geoIdentitySettingProvider).previousOsTimezone;
    if (previous == null || previous.isEmpty) {
      if (notify && mounted) {
        dialogs.showBanner(
          context.appLocalizations.geoIdentityTimezoneNothingToRestore,
        );
      }
      return;
    }
    final error = await GeoIdentityHost.setOsTimezone(
      previous,
      restrictToElevatedAllowlist: false,
    );
    if (error == null && mounted) {
      ref.read(geoIdentitySettingProvider.notifier).clearTimezoneHistory();
      setState(() => _timezoneNote = null);
      if (notify) {
        dialogs.showBanner(
          context.appLocalizations.geoIdentityTimezoneRestored(previous),
        );
      }
    } else if (notify && mounted && error != null) {
      dialogs.showBanner(
        context.appLocalizations.geoIdentityTimezoneAlignFailed(error),
      );
    }
  }

  bool get _hasVirtualNicCapture {
    if (system.isAndroid) {
      return ref.read(vpnSettingProvider).enable;
    }
    final tunEnable = ref.read(patchClashConfigProvider).tun.enable;
    final authorized = ref.read(tunAuthorizationStateProvider) is TunGrant;
    return tunEnable && authorized;
  }

  /// Full checklist when turning protect ON.
  Future<void> _enableProtect() async {
    final l10n = context.appLocalizations;
    setState(() {
      _busy = true;
      _statusMessage = l10n.geoIdentitySetupRunning;
      _report = null;
      _timezoneNote = null;
      _copiedProxyExports = false;
    });

    try {
      final geoNotifier = ref.read(geoIdentitySettingProvider.notifier);
      geoNotifier.setEnable(true);
      geoNotifier.setUseUsAcceptLanguage(true);

      final capture = resolveGeoIdentityCaptureActions(
        mode: ref.read(geoIdentitySettingProvider).captureMode,
        isDesktop: system.isDesktop,
        currentSystemProxy: ref.read(networkSettingProvider).systemProxy,
        currentTunEnable: ref.read(patchClashConfigProvider).tun.enable,
        currentVpnEnable: ref.read(vpnSettingProvider).enable,
      );
      if (capture.setSystemProxy == true) {
        ref
            .read(networkSettingProvider.notifier)
            .update((state) => state.copyWith(systemProxy: true));
      }
      if (capture.setTunEnable == true) {
        ref
            .read(patchClashConfigProvider.notifier)
            .update((state) => state.copyWith.tun(enable: true));
      }
      if (capture.setVpnEnable == true) {
        ref
            .read(vpnSettingProvider.notifier)
            .update((state) => state.copyWith(enable: true));
      }

      if (!ref.read(isStartProvider)) {
        setState(() => _statusMessage = l10n.geoIdentitySetupStarting);
        await ref.read(setupActionProvider.notifier).setRunning(true);
      } else {
        await ref
            .read(setupActionProvider.notifier)
            .applyProfile(silence: true);
      }
      if (!mounted) {
        return;
      }
      await _awaitCaptureReady();
      if (!mounted) {
        return;
      }

      final report = await _validateNetwork(quiet: true);
      if (!mounted) {
        return;
      }

      // Protect-on must not elevate from a remote timezone suggestion.
      if (!_hasVirtualNicCapture) {
        await _copyTerminalProxyExports(notify: false);
      }

      if (!mounted) {
        return;
      }
      final protected = report?.isProtected == true;
      setState(() {
        _busy = false;
        _statusMessage = report == null
            ? (_statusMessage ?? l10n.geoIdentityCheckFailed)
            : _messageForReport(report);
        _timezoneNote = null;
      });
      if (protected) {
        dialogs.showBanner(l10n.geoIdentitySetupDoneProtected);
      } else if (report == null) {
        dialogs.showBanner(l10n.geoIdentityCheckFailed);
      } else if (!report.looksUsExit) {
        dialogs.showBanner(l10n.geoIdentitySetupDoneNeedUsNode);
      } else {
        dialogs.showBanner(l10n.geoIdentityNetworkExposed);
      }
      if (_copiedProxyExports) {
        dialogs.showBanner(l10n.copySuccess);
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      ref.read(geoIdentitySettingProvider.notifier).setEnable(false);
      setState(() {
        _busy = false;
        _report = null;
        _statusMessage = _localizeCheckError(e.toString());
      });
      dialogs.showBanner(_localizeCheckError(e.toString()));
    }
  }

  Future<void> _disableProtect() async {
    final l10n = context.appLocalizations;
    setState(() {
      _busy = true;
      _statusMessage = l10n.geoIdentityTurningOff;
    });
    ref.read(geoIdentitySettingProvider.notifier).setEnable(false);
    await _restoreOsTimezoneIfNeeded();
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _report = null;
      _timezoneNote = null;
      _copiedProxyExports = false;
      _statusMessage = l10n.geoIdentityOffStatus;
    });
  }

  Future<void> _handleToggle(bool enable) async {
    if (_busy) {
      return;
    }
    if (enable) {
      await _enableProtect();
    } else {
      await _disableProtect();
    }
  }

  Widget _buildStatusBanner(BuildContext context) {
    final l10n = context.appLocalizations;
    final enabled = ref.watch(geoIdentitySettingProvider).enable;
    final isStart = ref.watch(isStartProvider);
    final protected = _report?.isProtected == true;
    final Color accent;
    final Glyph icon;
    final String title;
    if (_busy) {
      accent = context.colorScheme.tertiary;
      icon = AppGlyphs.clock;
      title = _statusMessage ?? l10n.geoIdentitySetupRunning;
    } else if (!enabled) {
      accent = context.colorScheme.onSurfaceVariant;
      icon = AppGlyphs.vpn;
      title = _statusMessage ?? l10n.geoIdentityOffStatus;
    } else if (!isStart) {
      accent = context.colorScheme.tertiary;
      icon = AppGlyphs.bolt;
      title = _statusMessage ?? l10n.geoIdentityNeedStart;
    } else if (_report == null) {
      accent = context.colorScheme.tertiary;
      icon = AppGlyphs.info;
      title = _statusMessage ?? l10n.geoIdentityPendingCheck;
    } else if (protected) {
      accent = context.colorScheme.primary;
      icon = AppGlyphs.account;
      title = l10n.geoIdentityNetworkGood;
    } else {
      accent = context.colorScheme.error;
      icon = AppGlyphs.warning;
      title = _statusMessage ?? _messageForReport(_report!);
    }

    final detail = _report == null
        ? null
        : [
            if (_report!.country != null) _report!.country,
            if (_report!.timezone != null) _report!.timezone,
            '${_report!.band} · ${_report!.score}',
          ].whereType<String>().join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: ShapeDecoration(
          color: accent.opacity12,
          shape: AppShape.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (_busy)
                  ActivityIndicator(size: 20, color: accent)
                else
                  GlyphIcon(icon, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: accent),
                  ),
                ),
                if (enabled && !_busy && !isStart)
                  TextButton(
                    onPressed: () {
                      ref.read(setupActionProvider.notifier).setRunning(true);
                    },
                    child: Text(l10n.start),
                  ),
                if (enabled &&
                    !_busy &&
                    isStart &&
                    _report != null &&
                    _report!.isProtected != true)
                  TextButton(
                    onPressed: () {
                      ref
                          .read(currentPageLabelProvider.notifier)
                          .toPage(PageLabel.proxies);
                    },
                    child: Text(l10n.proxies),
                  ),
                if (enabled && !_busy)
                  TextButton(
                    onPressed: () => _validateNetwork(),
                    child: Text(l10n.geoIdentityRecheck),
                  ),
              ],
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
            if (_timezoneNote != null) ...[
              const SizedBox(height: 8),
              Text(
                l10n.geoIdentityTimezoneAlignFailed(_timezoneNote!),
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: context.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecoveryActions(BuildContext context) {
    final l10n = context.appLocalizations;
    final previous = ref.watch(
      geoIdentitySettingProvider.select((state) => state.previousOsTimezone),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: Column(
        children: [
          ListItem(
            leading: const GlyphIcon(AppGlyphs.copy),
            title: Text(l10n.geoIdentityCopyTerminalProxy),
            subtitle: Text(l10n.geoIdentityCopyTerminalProxyShort),
            onTap: _busy ? null : () => _copyTerminalProxyExports(),
          ),
          ListItem(
            leading: const GlyphIcon(AppGlyphs.puzzle),
            title: Text(l10n.geoIdentityOpenGeoMirror),
            subtitle: Text(l10n.geoIdentityOpenGeoMirrorShort),
            onTap: () {
              dialogs.openUrl(GeoIdentityLinks.geoMirror);
            },
          ),
          if (!system.isAndroid)
            Builder(
              builder: (context) {
                final suggested = _report?.timezone?.trim();
                final canApply =
                    suggested != null &&
                    suggested.isNotEmpty &&
                    GeoIdentityHost.isAllowedElevatedTimezone(suggested);
                return ListItem(
                  leading: const GlyphIcon(AppGlyphs.clock),
                  title: Text(l10n.geoIdentityTimezone),
                  subtitle: Text(
                    canApply ? suggested : l10n.geoIdentityTimezoneMissing,
                  ),
                  onTap: _busy || !canApply
                      ? null
                      : () => _applySuggestedOsTimezone(notify: true),
                );
              },
            ),
          if (!system.isAndroid && previous != null && previous.isNotEmpty)
            ListItem(
              leading: const GlyphIcon(AppGlyphs.reset),
              title: Text(l10n.geoIdentityRestoreOsTimezone),
              subtitle: Text(l10n.geoIdentityRestoreOsTimezoneDesc(previous)),
              onTap: _busy
                  ? null
                  : () => _restoreOsTimezoneIfNeeded(notify: true),
            ),
        ],
      ),
    );
  }

  String _captureModeLabel(AppLocalizations l10n, GeoIdentityCaptureMode mode) {
    return switch (mode) {
      GeoIdentityCaptureMode.auto => l10n.geoIdentityCaptureModeAuto,
      GeoIdentityCaptureMode.tun => l10n.geoIdentityCaptureModeTun,
      GeoIdentityCaptureMode.systemProxy =>
        l10n.geoIdentityCaptureModeSystemProxy,
      GeoIdentityCaptureMode.both => l10n.geoIdentityCaptureModeBoth,
    };
  }

  String _captureModeValue(AppLocalizations l10n, GeoIdentityCaptureMode mode) {
    return switch (mode) {
      GeoIdentityCaptureMode.auto => l10n.auto,
      GeoIdentityCaptureMode.tun => l10n.tun,
      GeoIdentityCaptureMode.systemProxy => l10n.systemProxy,
      GeoIdentityCaptureMode.both => l10n.geoIdentityCaptureModeBothValue,
    };
  }

  String _captureModeMenuLabel(
    AppLocalizations l10n,
    GeoIdentityCaptureMode mode,
  ) {
    return switch (mode) {
      GeoIdentityCaptureMode.auto => l10n.auto,
      GeoIdentityCaptureMode.tun ||
      GeoIdentityCaptureMode.systemProxy ||
      GeoIdentityCaptureMode.both => _captureModeLabel(l10n, mode),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final enabled = ref.watch(geoIdentitySettingProvider).enable;

    return Scaffold(
      title: l10n.geoIdentity,
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              l10n.geoIdentityPurposeBody,
              style: AppTextStyle.callout
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ),
          ListItem.toggle(
            leading: const GlyphIcon(AppGlyphs.vpn),
            title: Text(l10n.geoIdentityProtectEnable),
            subtitle: Text(l10n.geoIdentityProtectToggleDesc),
            value: enabled,
            onChanged: _busy ? null : _handleToggle,
          ),
          ListItem.options(
            leading: const GlyphIcon(AppGlyphs.sliders),
            title: Text(l10n.geoIdentityCaptureMode),
            subtitle: Text(
              _captureModeLabel(
                l10n,
                ref.watch(
                  geoIdentitySettingProvider.select((s) => s.captureMode),
                ),
              ),
            ),
            options: GeoIdentityCaptureMode.values,
            value: ref.watch(
              geoIdentitySettingProvider.select((s) => s.captureMode),
            ),
            textBuilder: (mode) => _captureModeMenuLabel(l10n, mode),
            valueBuilder: (mode) => _captureModeValue(l10n, mode),
            onChanged: (mode) {
              if (_busy) {
                return;
              }
              ref
                  .read(geoIdentitySettingProvider.notifier)
                  .setCaptureMode(mode);
            },
          ),
          _buildStatusBanner(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l10n.geoIdentityHonestyLine,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ),
          if (system.isAndroid && enabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                l10n.geoIdentityTimezoneAndroidTip,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 8),
          _buildRecoveryActions(context),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
