import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/features/connection/tracker_info_list.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TrackerInfo _info(String id, {DateTime? start}) => TrackerInfo(
  id: id,
  start: start ?? DateTime.utc(2026, 1, 1),
  metadata: const Metadata(network: 'tcp', host: 'a.test'),
  chains: const ['DIRECT'],
  rule: 'MATCH',
  rulePayload: '',
);

void main() {
  test('searching narrows the remembered query', () {
    final controller = TrackerInfoListController();
    controller.search('alpha');
    expect(controller.value.query, 'alpha');
  });

  test('identical tracker lists leave the held list alone', () {
    final controller = TrackerInfoListController();
    final first = [_info('a'), _info('b')];
    controller.setTrackerInfos(first);
    final before = controller.value.trackerInfos;
    controller.setTrackerInfos(first);
    expect(identical(controller.value.trackerInfos, before), isTrue);
  });

  test('following keeps only the live head of a long list', () {
    final controller = TrackerInfoListController()
      ..setAutoScrollToEnd(true)
      ..setTrackerInfos([
        for (var index = 0; index < maxLiveConnectionsLength + 5; index++)
          _info('$index'),
      ]);

    expect(controller.value.trackerInfos.length, maxLiveConnectionsLength);
    expect(controller.value.trackerInfos.first.id, '0');
  });

  test('pausing keeps on-screen rows and accepts newcomers under the cap', () {
    final controller = TrackerInfoListController()
      ..setAutoScrollToEnd(true)
      ..setTrackerInfos([_info('a'), _info('b'), _info('c')])
      ..setAutoScrollToEnd(false)
      ..setTrackerInfos([_info('c'), _info('d'), _info('e')]);

    expect(controller.value.trackerInfos.map((info) => info.id), [
      'a',
      'b',
      'c',
      'd',
      'e',
    ]);
  });

  test('resuming following takes the live head again', () {
    final controller = TrackerInfoListController()
      ..setAutoScrollToEnd(false)
      ..setTrackerInfos([_info('old')])
      ..resumeAutoScrollToEnd([
        for (var index = 0; index < maxLiveConnectionsLength + 2; index++)
          _info('n$index'),
      ]);

    expect(controller.value.autoScrollToEnd, isTrue);
    expect(controller.value.trackerInfos.length, maxLiveConnectionsLength);
    expect(controller.value.trackerInfos.first.id, 'n0');
  });
}
