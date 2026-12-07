import 'package:fl_clash/features/connection/mitm_exchanges.dart';
import 'package:fl_clash/features/connection/mitm_timing.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/mitm.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

final _start = DateTime.utc(2026, 12, 7);
final _tracker = TrackerInfo(
  id: 'connection-1',
  start: _start,
  metadata: const Metadata(network: 'tcp', host: 'a.test', mitm: true),
  chains: const ['DIRECT'],
  rule: 'MATCH',
  rulePayload: '',
);

MitmExchangeSummary _summary({
  int id = 7,
  String method = 'GET',
  String url = 'https://a.test/new',
  int status = 200,
  bool pending = false,
  int responseSize = 2048,
  int duration = 35,
}) => MitmExchangeSummary(
  id: id,
  start: _start,
  pending: pending,
  duration: duration,
  method: method,
  url: url,
  status: status,
  responseSize: responseSize,
);

Future<ProviderContainer> _pumpExchanges(
  WidgetTester tester, {
  required MitmExchangeList list,
  Exception? error,
  TrackerInfo? tracker,
}) async {
  final container = ProviderContainer(
    overrides: [
      mitmExchangesProvider(
        _tracker.id,
      ).overrideWith((ref) async => error == null ? list : throw error),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        homeBuilder: (child) => HostScaffold(body: child),
        child: MitmExchangesView(trackerInfo: tracker ?? _tracker),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> _finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('an empty capturing list explains that nothing has arrived', (
    tester,
  ) async {
    await _pumpExchanges(tester, list: const MitmExchangeList(capturing: true));

    expect(find.text(l10n.noHttpRequests), findsOneWidget);
    expect(find.text(l10n.noHttpRequestsHint), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('capture off says so instead of waiting for requests', (
    tester,
  ) async {
    await _pumpExchanges(
      tester,
      list: const MitmExchangeList(capturing: false),
    );

    expect(find.text(l10n.httpCaptureOff), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a list that starts after the connection says requests are '
      'missing', (tester) async {
    await _pumpExchanges(
      tester,
      list: MitmExchangeList(
        capturing: true,
        since: _start.add(const Duration(minutes: 1)),
      ),
    );

    expect(find.text(l10n.httpRequestsMissing), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a failed read shows the error and a copy action', (
    tester,
  ) async {
    await _pumpExchanges(
      tester,
      list: const MitmExchangeList(),
      error: Exception('core gone'),
    );

    expect(find.text(l10n.httpRequestsReadFailed), findsOneWidget);
    expect(find.textContaining('core gone'), findsOneWidget);
    expect(find.text(l10n.copy), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a list of requests shows each path and opens none yet', (
    tester,
  ) async {
    await _pumpExchanges(
      tester,
      list: MitmExchangeList(
        capturing: true,
        since: _start.subtract(const Duration(minutes: 1)),
        exchanges: [
          _summary(),
          _summary(
            id: 8,
            method: 'POST',
            url: 'https://a.test/upload',
            pending: true,
            status: 0,
            responseSize: 0,
            duration: 0,
          ),
        ],
      ),
    );

    expect(find.text('/new'), findsOneWidget);
    expect(find.text('/upload'), findsOneWidget);
    expect(find.text('GET'), findsOneWidget);
    expect(find.text('POST'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('a timing card splits waiting from receiving', (tester) async {
    await tester.pumpWidget(
      TestApp(
        homeBuilder: (child) => HostScaffold(body: child),
        child: const TimingCard(waiting: 20, total: 50),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining(l10n.httpWaiting), findsOneWidget);
    expect(find.textContaining(l10n.httpReceiving), findsOneWidget);
    expect(find.textContaining('50'), findsWidgets);
    await _finish(tester);
  });
}
