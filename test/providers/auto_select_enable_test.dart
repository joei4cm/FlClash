import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/core_mocks.dart';
import '../helpers/test_profiles.dart';

bool refuse = false;

class _RecordingProxyGroups extends ProxyGroups {
  _RecordingProxyGroups(this.initial, this.puts);

  final List<ProxyGroup> initial;
  final List<ProxyGroup> puts;

  @override
  Stream<List<ProxyGroup>> build(int profileId) => Stream.value(initial);

  @override
  bool put(ProxyGroup proxyGroup) {
    puts.add(proxyGroup);
    return !refuse;
  }
}

class _RecordingSetupAction extends SetupAction {
  static List<({bool silence, bool force})> applies = [];

  @override
  Future<bool> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    applies.add((silence: silence, force: force));
    return true;
  }
}

const _auto = Group(
  name: 'Auto',
  type: GroupType.URLTest,
  now: 'HK-01',
  all: [Proxy(name: 'HK-01', type: 'ss')],
);

void main() {
  late CoreMocks mocks;
  late List<ProxyGroup> puts;

  setUp(() {
    mocks = coreMocks();
    puts = [];
    refuse = false;
    _RecordingSetupAction.applies = [];
    when(
      () => mocks.api.selectProxy(any(), any()),
    ).thenAnswer((_) async => (changed: true, seq: 1));
    when(mocks.api.closeConnections).thenAnswer((_) async {});
    when(mocks.api.resetNetwork).thenAnswer((_) async {});
  });

  Future<(ProviderContainer, WidgetRef)> pump(
    WidgetTester tester, {
    Profile? profile,
    List<Group> groups = const [],
    List<ProxyGroup> stored = const [],
  }) async {
    final container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(mocks.controller),
        profilesProvider.overrideWith(() => TestProfiles([?profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile?.id),
        proxyGroupsProvider.overrideWith2(
          (_) => _RecordingProxyGroups(stored, puts),
        ),
        setupActionProvider.overrideWith(_RecordingSetupAction.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(groupsProvider.notifier).value = groups;
    container.listen(currentProfileProvider, (_, _) {});
    late WidgetRef captured;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (_, ref, _) {
            captured = ref;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return (container, captured);
  }

  testWidgets('reports a missing profile', (tester) async {
    final (_, ref) = await pump(tester);

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.message, 'no_profile');
    expect(puts, isEmpty);
  });

  testWidgets('hands an existing auto group back to the Core', (tester) async {
    final (container, ref) = await pump(
      tester,
      profile: const Profile(
        id: 1,
        autoUpdateDuration: Duration.zero,
        selectedMap: {'Auto': 'HK-01'},
        currentGroupName: 'Other',
      ),
      groups: [_auto],
    );

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.enabledExisting, isTrue);
    expect(result.groupName, 'Auto');
    verify(() => mocks.api.selectProxy('Auto', '')).called(1);
    verify(mocks.api.resetNetwork).called(1);
    verifyNever(mocks.api.closeConnections);
    final profile = container.read(currentProfileProvider);
    expect(profile?.selectedMap, {'Auto': ''});
    expect(profile?.currentGroupName, 'Auto');
    expect(puts, isEmpty);
    debouncer.cancel(FunctionTag.updateGroups);
  });

  testWidgets('creates Auto and PROXY for a profile with no groups', (
    tester,
  ) async {
    final (container, ref) = await pump(
      tester,
      profile: const Profile(id: 1, autoUpdateDuration: Duration.zero),
    );

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.createdGroups, isTrue);
    expect(result.groupName, flClashAutoGroupName);
    expect(
      [for (final group in puts) group.name],
      [flClashAutoGroupName, flClashProxyGroupName],
    );
    expect(puts.first.type, GroupType.URLTest);
    expect(puts.first.includeAllProxies, isTrue);
    expect(puts.last.type, GroupType.Selector);
    expect(puts.last.proxies, [flClashAutoGroupName, 'DIRECT', 'REJECT']);
    expect(
      container.read(currentProfileProvider)?.currentGroupName,
      flClashProxyGroupName,
    );
    expect(_RecordingSetupAction.applies, [(silence: true, force: true)]);
  });

  testWidgets('adds only Auto beside groups the profile already has', (
    tester,
  ) async {
    final (container, ref) = await pump(
      tester,
      profile: const Profile(id: 1, autoUpdateDuration: Duration.zero),
      stored: const [ProxyGroup(id: 5, name: 'Mine', type: GroupType.Selector)],
    );

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.createdGroups, isTrue);
    expect([for (final group in puts) group.name], [flClashAutoGroupName]);
    expect(
      container.read(currentProfileProvider)?.currentGroupName,
      flClashAutoGroupName,
    );
  });

  testWidgets('keeps an Auto the profile already stores', (tester) async {
    final (_, ref) = await pump(
      tester,
      profile: const Profile(id: 1, autoUpdateDuration: Duration.zero),
      stored: const [
        ProxyGroup(id: 5, name: flClashAutoGroupName, type: GroupType.URLTest),
      ],
    );

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.createdGroups, isTrue);
    expect(puts, isEmpty);
    expect(_RecordingSetupAction.applies, hasLength(1));
  });

  testWidgets('reports a group the store refuses', (tester) async {
    refuse = true;
    final (_, ref) = await pump(
      tester,
      profile: const Profile(id: 1, autoUpdateDuration: Duration.zero),
    );

    final result = await enableAutoSelectWithContainer(ref);

    expect(result.message, 'create_failed');
    expect(_RecordingSetupAction.applies, isEmpty);
  });
}
