import 'package:fl_clash/common/constant.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('live UI lists stay below previous multi-thousand caps', () {
    expect(maxLogsLength, lessThanOrEqualTo(500));
    expect(maxRequestsLength, lessThanOrEqualTo(400));
    expect(maxDnsQueriesLength, lessThanOrEqualTo(500));
    expect(maxLiveConnectionsLength, lessThanOrEqualTo(250));
    expect(pausedMaxLogsLength, maxLogsLength * 2);
    expect(pausedMaxRequestsLength, maxRequestsLength * 2);
    expect(pausedMaxDnsQueriesLength, maxDnsQueriesLength * 2);
    expect(trafficSampleLength, lessThanOrEqualTo(16));
  });
}
