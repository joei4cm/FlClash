import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/auto_select_sticky.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Banner for url-test / fallback groups: region chips from node names, plus
/// restore-auto when the user has pinned a proxy.
class AutoGroupBar extends ConsumerStatefulWidget {
  final Group group;

  const AutoGroupBar({super.key, required this.group});

  @override
  ConsumerState<AutoGroupBar> createState() => _AutoGroupBarState();
}

class _AutoGroupBarState extends ConsumerState<AutoGroupBar> {
  String? _testingGeo;

  Group get group => widget.group;

  Future<void> _restoreAuto() async {
    AutoSelectSticky.clearStickyGeoForGroup(ref, group.name);
    ref
        .read(profilesActionProvider.notifier)
        .clearCurrentSelectedMap(group.name);
    final proxies = ref.read(proxiesActionProvider.notifier);
    await proxies.changeProxy(groupName: group.name, proxyName: '');
    proxies.updateGroupsDebounce();
  }

  Future<void> _pickGeo(String geo) async {
    if (_testingGeo != null) {
      return;
    }
    setState(() => _testingGeo = geo);
    try {
      await AutoSelectSticky.selectGeo(ref, group: group, geo: geo);
    } finally {
      if (mounted) {
        setState(() => _testingGeo = null);
      }
    }
  }

  Widget _buildHeader(
    BuildContext context, {
    required String typeLabel,
    required String currentName,
    required String? activeGeo,
    required String? overrideName,
    required String? selectedName,
  }) {
    final l10n = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final detailStyle = AppTextStyle.footnote
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant);
    final hasOverride = overrideName != null && overrideName.isNotEmpty;
    return Row(
      children: [
        GlyphIcon(
          AppGlyphs.bolt,
          size: 18,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.autoGroupTitle(typeLabel),
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
              Text(
                hasOverride
                    ? l10n.autoGroupOverride(selectedName ?? overrideName)
                    : l10n.autoGroupCurrent(currentName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: detailStyle,
              ),
              if (activeGeo != null)
                Text(
                  _testingGeo != null
                      ? l10n.autoGroupTestingRegion(_testingGeo!)
                      : l10n.autoGroupStickyRegion(activeGeo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: detailStyle,
                ),
            ],
          ),
        ),
        if (hasOverride && _testingGeo == null)
          TextButton(
            onPressed: _restoreAuto,
            child: Text(l10n.restoreAutoSelect),
          ),
      ],
    );
  }

  Widget _buildRegions(
    BuildContext context, {
    required Map<String, List<String>> byGeo,
    required String? activeGeo,
  }) {
    final l10n = context.appLocalizations;
    final geos = [
      for (final geo in proxyGeoRegionOrder)
        if (byGeo.containsKey(geo)) geo,
      for (final geo in byGeo.keys)
        if (!proxyGeoRegionOrder.contains(geo)) geo,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          l10n.autoGroupPickRegion,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final geo in geos)
              Chip(
                label: _regionLabel(l10n, geo, byGeo[geo]?.length ?? 0),
                selected: activeGeo == geo,
                onPressed: _testingGeo == null ? () => _pickGeo(geo) : null,
              ),
          ],
        ),
      ],
    );
  }

  String _regionLabel(AppLocalizations l10n, String geo, int count) {
    final label = l10n.autoGroupRegionNodes(geo, count);
    return _testingGeo == geo ? '… $label' : label;
  }

  @override
  Widget build(BuildContext context) {
    if (!group.type.isComputedSelected) {
      return const SizedBox.shrink();
    }
    final l10n = context.appLocalizations;
    final overrideName = ref.watch(proxyNameProvider(group.name));
    final selectedName = ref.watch(selectedProxyNameProvider(group.name));
    final profileId = ref.watch(currentProfileIdProvider);
    final stickyGeo = ref.watch(
      appSettingProvider.select(
        (state) => stickyGeoForGroup(
          state.autoSelectStickyGeoByGroup,
          profileId: profileId,
          groupName: group.name,
        ),
      ),
    );
    final currentName = selectedName ?? group.realNow;
    final typeLabel = switch (group.type) {
      GroupType.URLTest => l10n.groupTypeUrlTest,
      GroupType.Smart => l10n.groupTypeSmart,
      _ => l10n.groupTypeFallback,
    };
    final byGeo = groupProxyNamesByGeo(group.all.map((proxy) => proxy.name));
    final activeGeo =
        stickyGeo ??
        (currentName.isEmpty ? null : inferProxyGeoRegion(currentName));
    final level = context.raisedSurfaceLevel;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: level.colorOf(context.colorScheme),
        shape: AppShape.md,
      ),
      child: SurfaceScope(
        level: level,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(
                context,
                typeLabel: typeLabel,
                currentName: currentName,
                activeGeo: activeGeo,
                overrideName: overrideName,
                selectedName: selectedName,
              ),
              if (byGeo.isNotEmpty)
                _buildRegions(context, byGeo: byGeo, activeGeo: activeGeo),
            ],
          ),
        ),
      ),
    );
  }
}
