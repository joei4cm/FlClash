import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AutoSelectResult {
  final bool enabledExisting;
  final bool createdGroups;
  final String? groupName;
  final String? message;

  const AutoSelectResult({
    this.enabledExisting = false,
    this.createdGroups = false,
    this.groupName,
    this.message,
  });
}

Future<AutoSelectResult> enableAutoSelectWithContainer(WidgetRef ref) async {
  final groups = ref.read(groupsProvider);
  final existingAuto = groups.cast<Group?>().firstWhere(
    (group) => group?.type.isComputedSelected == true,
    orElse: () => null,
  );
  if (existingAuto != null) {
    final autoGroups = groups
        .where((group) => group.type.isComputedSelected)
        .toList();
    for (final group in autoGroups) {
      ref
          .read(profilesActionProvider.notifier)
          .clearCurrentSelectedMap(group.name);
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(
            groupName: group.name,
            proxyName: '',
            closeConnections: false,
          );
    }
    ref
        .read(proxiesActionProvider.notifier)
        .updateCurrentGroupName(existingAuto.name);
    ref.read(proxiesActionProvider.notifier).updateGroupsDebounce();
    return AutoSelectResult(
      enabledExisting: true,
      groupName: existingAuto.name,
    );
  }

  final profile = ref.read(currentProfileProvider);
  if (profile == null) {
    return const AutoSelectResult(message: 'no_profile');
  }

  final created = await _createAutoGroups(ref, profile.id);
  if (created == null) {
    return const AutoSelectResult(message: 'create_failed');
  }

  ref
      .read(profilesActionProvider.notifier)
      .clearCurrentSelectedMap(flClashAutoGroupName);
  ref
      .read(proxiesActionProvider.notifier)
      .updateCurrentGroupName(
        created ? flClashProxyGroupName : flClashAutoGroupName,
      );

  await ref
      .read(setupActionProvider.notifier)
      .applyProfile(silence: true, force: true);

  return const AutoSelectResult(
    createdGroups: true,
    groupName: flClashAutoGroupName,
  );
}

/// Returns whether a PROXY selector was created beside Auto, or null when the
/// store refused a group.
Future<bool?> _createAutoGroups(WidgetRef ref, int profileId) async {
  final testUrl = ref.read(realTestUrlProvider());
  // Held open so the autoDispose store cannot go away while it still loads.
  final subscription = ref.listenManual(
    proxyGroupsProvider(profileId),
    (_, _) {},
  );
  try {
    final notifier = ref.read(proxyGroupsProvider(profileId).notifier);
    final existing = await ref.read(proxyGroupsProvider(profileId).future);
    final newAuto = ProxyGroup(
      id: snowflake.id,
      name: flClashAutoGroupName,
      type: GroupType.URLTest,
      includeAllProxies: true,
      url: testUrl,
      interval: 300,
      lazy: true,
    );
    // A profile with no groups of its own gets a minimal Auto + PROXY pair;
    // one that has some only gains FlClash Auto.
    if (existing.isEmpty) {
      final newProxy = ProxyGroup(
        id: snowflake.id,
        name: flClashProxyGroupName,
        type: GroupType.Selector,
        proxies: [flClashAutoGroupName, 'DIRECT', 'REJECT'],
      );
      return notifier.put(newAuto) && notifier.put(newProxy) ? true : null;
    }
    if (existing.any((item) => item.name == flClashAutoGroupName)) {
      return false;
    }
    return notifier.put(newAuto) ? false : null;
  } finally {
    subscription.close();
  }
}
