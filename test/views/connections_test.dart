import 'dart:async';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/connection/tracker_speed_ranker.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/tracker_speed_sampler.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/connection/requests.dart';
import 'package:fl_clash/widgets/record.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/core_connections.dart';
import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

TrackerInfo _tracker({
  required String id,
  String host = 'example.com',
  String process = 'curl',
  List<String> chains = const ['Proxy'],
  int upload = 0,
  int download = 0,
  DateTime? start,
  bool mitm = false,
}) {
  return TrackerInfo(
    id: id,
    upload: upload,
    download: download,
    start: start ?? DateTime.utc(2026),
    metadata: Metadata(
      network: 'tcp',
      host: host,
      destinationIP: '1.1.1.1',
      destinationPort: '443',
      process: process,
      mitm: mitm,
    ),
    chains: chains,
    rule: 'DOMAIN',
    rulePayload: host,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockCoreHandlerInterface core;
  late ProviderContainer container;

  setUpAll(() {
    core = MockCoreHandlerInterface();
  });

  setUp(() {
    reset(core);
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
      ],
    );
    globalState.container = container;
    container.read(coreStatusProvider.notifier).value = CoreStatus.connected;
  });

  tearDown(() => container.dispose());

  Future<void> pumpConnections(
    WidgetTester tester, {
    double width = 1400,
    RequestFeed? initialFeed,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: RequestsView(initialFeed: initialFeed)),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Recent requests and the live table both read the core, through different
  /// presenters. A page that can show either one has to stub both.
  void whenFeeds(Future<List<TrackerInfo>> Function() read) {
    whenConnections<RankedTrackerInfos>(core, read);
    whenConnections<ConnectionPoll>(core, read);
  }

  Future<void> pumpSettled(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(commonDuration);
  }

  Future<void> teardownView(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('shows the empty state when core reports no connections', (
    tester,
  ) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => const <TrackerInfo>[],
    );

    await pumpConnections(tester);

    expect(find.byType(NullStatus), findsOneWidget);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('lists a connection the Core reports that no event told of', (
    tester,
  ) async {
    final pending = Completer<List<TrackerInfo>>();
    whenConnections<RankedTrackerInfos>(core, () => pending.future);

    await pumpConnections(tester);
    expect(find.textContaining('alpha.test'), findsNothing);

    pending.complete([_tracker(id: 'a', host: 'alpha.test')]);
    await tester.pump();
    await pumpSettled(tester);

    expect(find.byType(NullStatus), findsNothing);
    expect(find.textContaining('alpha.test'), findsWidgets);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('shows the connections it holds while its page is pushed in', (
    tester,
  ) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => [_tracker(id: 'a', host: 'alpha.test')],
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(CardPageRoute<void>(builder: (_) => const RequestsView())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));

    final route = ModalRoute.of(tester.element(find.byType(RequestsView)))!;
    expect(route.animation!.isAnimating, isTrue);
    expect(find.textContaining('alpha.test'), findsNothing);

    // The loading hold waits out real time while the route's spinner ticks,
    // then paints the connection the page already read.
    for (var frame = 0; frame < 24; frame++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(route.animation!.isCompleted, isTrue);
    expect(find.textContaining('alpha.test'), findsWidgets);

    await teardownView(tester);
  });

  testWidgets('renders one row per reported connection', (tester) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => [
        _tracker(id: 'a', host: 'alpha.test'),
        _tracker(id: 'b', host: 'beta.test'),
      ],
    );

    await pumpConnections(tester);
    await pumpSettled(tester);

    expect(find.byType(NullStatus), findsNothing);
    expect(find.textContaining('alpha.test'), findsWidgets);
    expect(find.textContaining('beta.test'), findsWidgets);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('lists the newest connection first, whatever its traffic', (
    tester,
  ) async {
    final reported = [
      _tracker(id: 'a', host: 'alpha.test', download: 100),
      _tracker(id: 'b', host: 'beta.test', upload: 300, download: 300),
      _tracker(
        id: 'c',
        host: 'gamma.test',
        download: 300,
        start: DateTime.utc(2026, 3),
      ),
    ];
    whenFeeds(() async => reported);

    for (final width in [1400.0, 600.0]) {
      await pumpConnections(
        tester,
        width: width,
        initialFeed: RequestFeed.recent,
      );
      await pumpSettled(tester);

      double topOf(String host) =>
          tester.getTopLeft(find.textContaining(host).first).dy;
      expect(
        topOf('gamma.test'),
        lessThan(topOf('beta.test')),
        reason: '$width',
      );
      expect(
        topOf('beta.test'),
        lessThan(topOf('alpha.test')),
        reason: '$width',
      );
    }
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('a wide page closes a row from its menu and keeps the rows '
      'where they are', (tester) async {
    var connections = [
      _tracker(id: 'a', host: 'alpha.test', chains: const ['Tokyo', 'Proxy']),
      _tracker(id: 'b', host: 'beta.test'),
    ];
    whenFeeds(() async => connections);
    when(() => core.closeConnection(any())).thenAnswer((_) async {});

    await pumpConnections(tester, initialFeed: RequestFeed.recent);
    await pumpSettled(tester);

    expect(find.byType(TrackerInfoTableRow), findsNWidgets(2));

    double topOf(String host) =>
        tester.getTopLeft(find.textContaining(host).first).dy;
    final alphaTop = topOf('alpha.test');
    final betaTop = topOf('beta.test');

    await tester.longPress(find.textContaining('alpha.test').first);
    await tester.pumpAndSettle();
    connections = [connections.last];
    await tester.tap(find.text('Close connection'));
    await tester.pumpAndSettle();

    verify(() => core.closeConnection('a')).called(1);
    await pumpSettled(tester);
    expect(container.read(requestsProvider)['a']!.isActive, isFalse);
    expect(topOf('alpha.test'), alphaTop);
    expect(topOf('beta.test'), betaTop);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('a live table keeps the totals ahead of protocol and duration', (
    tester,
  ) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => [
        _tracker(id: 'a', host: 'alpha.test', upload: 512, download: 1536),
      ],
    );

    await pumpConnections(tester, width: 1100);
    await pumpSettled(tester);

    expect(find.text('Downloaded'), findsOneWidget);
    expect(find.text('Uploaded'), findsOneWidget);
    expect(find.text('1.5KB'), findsOneWidget);
    expect(find.text('512B'), findsOneWidget);
    expect(find.text('Protocol'), findsNothing);
    expect(find.text('Duration'), findsNothing);

    tester.view.physicalSize = const Size(900, 1000);
    await tester.pump();

    expect(find.text('Traffic'), findsOneWidget);
    expect(find.text('2KB'), findsOneWidget);
    expect(find.text('Downloaded'), findsNothing);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('a table marks a decrypted connection in its target', (
    tester,
  ) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => [
        _tracker(id: 'a', host: 'alpha.test', mitm: true),
        _tracker(id: 'b', host: 'beta.test'),
      ],
    );

    await pumpConnections(tester, width: 900);
    await pumpSettled(tester);

    expect(find.byType(TrackerInfoTableRow), findsNWidgets(2));
    final decrypted = tester
        .widgetList<TrackerInfoTableRow>(find.byType(TrackerInfoTableRow))
        .singleWhere((row) => row.trackerInfo.id == 'a');
    expect(decrypted.trackerInfo.metadata.mitm, isTrue);
    if (rsFeature) {
      final label = find.widgetWithText(RecordLabel, 'MITM');
      expect(label, findsOneWidget);
      expect(
        find.ancestor(
          of: label,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is TrackerTargetText && widget.trackerInfo.id == 'a',
          ),
        ),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('the menu closes every open connection once that is confirmed', (
    tester,
  ) async {
    whenConnections<ConnectionPoll>(
      core,
      () async => [_tracker(id: 'a', host: 'alpha.test')],
    );
    when(() => core.closeConnections()).thenAnswer((_) async {});

    await pumpConnections(tester, width: 600);
    await pumpSettled(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byGlyph(AppGlyphs.more),
      ),
    );
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('a sorted table keeps its order across polls', (tester) async {
    var connections = [
      _tracker(id: 'a', host: 'alpha.test', process: 'zsh', download: 300),
      _tracker(id: 'b', host: 'beta.test', process: 'curl', download: 200),
      _tracker(id: 'c', host: 'gamma.test', process: 'make', download: 100),
    ];
    whenConnections<RankedTrackerInfos>(core, () async => connections);

    await pumpConnections(tester);
    await pumpSettled(tester);

    List<String> ids() => [
      for (final row in tester.widgetList<TrackerInfoTableRow>(
        find.byType(TrackerInfoTableRow),
      ))
        row.trackerInfo.id,
    ];
    expect(ids(), ['a', 'b', 'c']);

    await tester.tap(find.text('Process'));
    await tester.pump();
    expect(ids(), ['b', 'c', 'a']);

    connections = [connections[2], connections[1], connections[0]];
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(ids(), ['b', 'c', 'a']);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('keeps the empty state when core throws', (tester) async {
    whenFeeds(() async => throw StateError('core down'));

    await pumpConnections(tester);

    expect(find.byType(NullStatus), findsOneWidget);
    expect(tester.takeException(), null);

    await teardownView(tester);
  });

  testWidgets('a late snapshot closes only the connections opened before it '
      'was asked for', (tester) async {
    final pending = Completer<List<TrackerInfo>>();
    whenFeeds(() => pending.future);
    final requests = container.read(requestsProvider.notifier);
    requests.addRequest(
      _tracker(
        id: 'before',
        start: DateTime.now().subtract(const Duration(seconds: 5)),
      ),
    );

    await pumpConnections(tester, initialFeed: RequestFeed.recent);
    requests.addRequest(_tracker(id: 'after', start: DateTime.now()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    pending.complete(const []);
    await tester.pump();
    await tester.pump();

    final log = container.read(requestsProvider);
    expect(log['before']!.isActive, isFalse);
    expect(log['after']!.isActive, isTrue);

    await teardownView(tester);
  });

  testWidgets('stops polling once the view is disposed', (tester) async {
    whenConnections<RankedTrackerInfos>(
      core,
      () async => const <TrackerInfo>[],
    );

    await pumpConnections(tester);
    await teardownView(tester);
    clearInteractions(core);

    await tester.pump(const Duration(seconds: 3));

    verifyNever(() => core.getConnectionsWith<RankedTrackerInfos>(any()));
  });

  testWidgets('one page switches between recent requests and what is open, '
      'polling only for the latter', (tester) async {
    final requests = container.read(requestsProvider.notifier);
    requests.value = ConnectionLog(500);
    requests.addRequest(_tracker(id: 'old', host: 'finished.test'));
    whenConnections<ConnectionPoll>(core, () async => const []);
    whenConnections<RankedTrackerInfos>(
      core,
      () async => [_tracker(id: 'open', host: 'open.test')],
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          child: RequestsView(initialFeed: RequestFeed.recent),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('finished.test'), findsWidgets);
    expect(find.byTooltip('Close all active connections'), findsNothing);
    verifyNever(() => core.getConnectionsWith<RankedTrackerInfos>(any()));

    await tester.tap(find.text('Recent requests'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('open.test'), findsWidgets);
    expect(find.textContaining('finished.test'), findsNothing);
    expect(find.byTooltip('Close all active connections'), findsOneWidget);

    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recent requests'));
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    clearInteractions(core);
    await tester.pump(const Duration(seconds: 3));

    expect(find.textContaining('finished.test'), findsWidgets);
    verifyNever(() => core.getConnectionsWith<RankedTrackerInfos>(any()));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
