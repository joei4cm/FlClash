part of '../action.dart';

typedef BuiltProfile = ({
  String yaml,
  String md5,
  ConfigCounts counts,
  SetupBase? base,
  int ignoredInbounds,
});

class _SetupProfileBuilder {
  _SetupProfileBuilder(this._readRef, this._core);

  final Ref Function() _readRef;
  final CoreController Function() _core;
  ({String digest, Set<String> names})? _outboundNames;

  Ref get _ref => _readRef();

  Future<BuiltProfile> build({
    required SetupState setupState,
    required ConfigInputs inputs,
  }) async {
    final core = _core();
    final profileId = setupState.profileId;
    final defaultUA = globalState.packageInfo.ua;
    final isCustom = setupState.profileType == ProfileType.custom;
    final scriptContent = isCustom ? null : await setupState.script?.content;
    final hasScript = scriptContent?.isNotEmpty == true;
    final profileBase = profileId != null && !isCustom && !hasScript
        ? await core.getProfileBase(profileId)
        : null;
    Map<String, dynamic> rawConfig = isCustom
        ? {
            'proxies': appProxiesPayload(
              setupState.appProxies,
              dialers: setupState.proxyDialers,
              groups: setupState.proxyGroups,
            ),
          }
        : profileBase?.base.config ??
              (profileId == null ? {} : await core.readConfig(profileId));
    final proxyGroups = setupState.proxyGroups;
    final rules = isCustom ? setupState.rules : <Rule>[];
    var ignoredInbounds = 0;
    if (setupState.profileType == ProfileType.url) {
      (config: rawConfig, :ignoredInbounds) = sanitizeSubscriptionConfig(
        rawConfig,
        trustInbounds: setupState.trustInbounds,
      );
    }
    if (hasScript) {
      rawConfig = await handleEvaluate(scriptContent!, rawConfig);
    }
    final directory = await appPath.profilesPath;
    final hasCustomExit =
        setupState.addedRules.any((rule) => rule.customExit) ||
        setupState.mitmModules.any((module) => module.policies.isNotEmpty);
    final injected = await _resolveInjectedProviders(
      setupState,
      proxyGroups: proxyGroups,
      rules: rules,
    );
    final strategyInjection = await _strategyLaneInjection(
      profileId: profileId,
      isCustom: isCustom,
      setupState: setupState,
      policies: inputs.strategyLanePolicies,
    );
    final res = await makeRealProfileTask(
      MakeRealProfileState(
        rules: rules,
        proxyGroups: proxyGroups,
        injectedProxyProviders: injected.proxies,
        injectedRuleProviders: injected.rules,
        profilesPath: directory,
        profileId: profileId,
        rawConfig: rawConfig,
        realPatchConfig: inputs.patchConfig,
        overrides: setupState.overrides,
        bypassPrivateRoute: inputs.bypassPrivateRoute,
        appendSystemDns: inputs.appendSystemDns,
        addedRules: setupState.addedRules,
        defaultUA: defaultUA,
        authentication: inputs.authentication.credentials,
        exitTargets: setupState.exitTargets,
        outboundNames: switch ((profileId, profileBase)) {
          (final id?, final base?) when hasCustomExit => await _outboundNamesOf(
            core,
            id,
            base.base.digest,
          ),
          _ => null,
        },
        defaultExitTarget: profileBase == null
            ? null
            : lastMatchTarget(profileBase.base.matchRules),
        safeMode: _ref.read(safeModeProvider),
        mitmModules: setupState.mitmModules,
        tailscale: await inputs.tailscale.withDefaultHostname(
          () => _ref.read(tailnetDefaultHostnameProvider.future),
        ),
        tailscaleKeepCidrs: inputs.tailscaleKeepCidrs,
        keepOverlay: profileBase != null,
        strategyLaneGroups: strategyInjection.groups,
        strategyLaneRules: strategyInjection.rules,
      ),
    );
    if (profileBase == null) {
      return (
        yaml: res.yaml,
        md5: res.md5,
        counts: res.counts,
        base: null,
        ignoredInbounds: ignoredInbounds,
      );
    }
    final (:base, :path) = profileBase;
    return (
      yaml: res.yaml,
      md5: '${res.md5}${base.digest}'.toMd5(),
      counts: (
        groups: res.counts.groups + base.proxyGroups,
        proxies: res.counts.proxies + base.proxies,
        rules: res.counts.rules + base.rules,
      ),
      base: SetupBase(path: path, overlay: res.overlay ?? const {}),
      ignoredInbounds: ignoredInbounds,
    );
  }

  Future<StrategyLaneInjection> _strategyLaneInjection({
    required int? profileId,
    required bool isCustom,
    required SetupState setupState,
    required Map<String, String> policies,
  }) async {
    if (profileId == null ||
        !profileHasStrategyLaneOverrides(policies, profileId)) {
      return const StrategyLaneInjection();
    }
    final List<ProxyGroup> strategyGroups;
    final Set<String> strategyProxies;
    if (isCustom) {
      strategyGroups = setupState.proxyGroups;
      strategyProxies = setupState.appProxies.map((item) => item.name).toSet();
    } else {
      final summary = await _profileOutboundsSummary(profileId);
      strategyGroups = summary.groups;
      strategyProxies = summary.proxyNames;
    }
    return buildStrategyLaneInjection(
      profileId: profileId,
      policies: policies,
      proxyGroups: strategyGroups,
      rules: const [],
      testUrl: _ref.read(realTestUrlProvider()),
      availableProxyNames: {
        ...strategyProxies,
        for (final group in strategyGroups) ...?group.proxies,
      },
    );
  }

  Future<({List<ProxyGroup> groups, Set<String> proxyNames})>
  _profileOutboundsSummary(int profileId) async {
    final raw = await _core().getProfileOutbounds(profileId);
    final groupsRaw = raw['proxy-groups'];
    final parsed = <ProxyGroup>[];
    if (groupsRaw is List) {
      for (final item in groupsRaw) {
        if (item is! Map) {
          continue;
        }
        final name = item['name']?.toString() ?? '';
        if (name.isEmpty) {
          continue;
        }
        final GroupType groupType;
        try {
          groupType = GroupType.parse(item['type']?.toString() ?? '');
        } catch (_) {
          continue;
        }
        final members = item['proxies'];
        parsed.add(
          ProxyGroup(
            id: 0,
            name: name,
            type: groupType,
            proxies: members is List
                ? [
                    for (final member in members)
                      if (member != null) member.toString(),
                  ]
                : null,
          ),
        );
      }
    }
    final proxies = raw['proxies'];
    final proxyNames = proxies is! List
        ? const <String>{}
        : {
            for (final item in proxies)
              if (item is Map && item['name'] != null) item['name'].toString(),
          };
    return (groups: parsed, proxyNames: proxyNames);
  }

  Future<Set<String>> _outboundNamesOf(
    CoreController core,
    int profileId,
    String digest,
  ) async {
    final cached = _outboundNames;
    if (cached != null && cached.digest == digest) {
      return cached.names;
    }
    final outbounds = await core.getProfileOutbounds(profileId);
    final names = outboundNamesOf(outbounds);
    _outboundNames = (digest: digest, names: names);
    return names;
  }

  /// Only what the custom profile actually references is injected, so an
  /// app-level provider costs nothing in the profiles that never name it.
  Future<({Map<String, dynamic> proxies, Map<String, dynamic> rules})>
  _resolveInjectedProviders(
    SetupState setupState, {
    required List<ProxyGroup> proxyGroups,
    required List<Rule> rules,
  }) async {
    final usedProxyProviders = <String>{
      for (final proxyGroup in proxyGroups) ...?proxyGroup.use,
    };
    final usedRuleProviders = <String>{
      for (final rule in rules) ...rule.ruleSets,
      if (setupState.profileType == ProfileType.custom)
        ...setupState.overrides.ruleSets,
    };
    if (usedProxyProviders.isEmpty && usedRuleProviders.isEmpty) {
      return (
        proxies: const <String, dynamic>{},
        rules: const <String, dynamic>{},
      );
    }
    final options = setupState.overrides.proxyProviders;
    final proxies = <String, dynamic>{};
    for (final entry in setupState.profileProviders.entries) {
      if (!usedProxyProviders.contains(entry.key)) {
        continue;
      }
      proxies[entry.key] = {
        'type': 'file',
        'path': await appPath.getProfilePath(entry.value.toString()),
        ...?options[entry.key]?.definition,
      };
    }
    final clashProvidersAction = _ref.read(
      clashProvidersActionProvider.notifier,
    );
    final ruleProviders = <String, dynamic>{};
    for (final provider in setupState.clashProviders) {
      if (!usedRuleProviders.contains(provider.label)) {
        continue;
      }
      final prepared = await clashProvidersAction.prepare(provider);
      ruleProviders[prepared.label] = prepared.definition(await prepared.path);
    }
    return (proxies: proxies, rules: ruleProviders);
  }
}
