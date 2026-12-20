import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/config/tailscale.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../helpers/core_mocks.dart';
import '../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pumpView(
    WidgetTester tester, {
    List<Override> overrides = const [],
    bool isAndroid = true,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        tailnetDefaultHostnameProvider.overrideWith((_) async => 'mi-11'),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(800, 1600));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: TailscaleView(isAndroid: isAndroid),

        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  String? hintOfDialog(WidgetTester tester) =>
      tester.widget<InputDialog>(find.byType(InputDialog)).hintText;

  testWidgets('an empty field says what leaving it empty means', (
    tester,
  ) async {
    final container = await pumpView(tester);
    const controlServer = 'Optional, empty uses official Tailscale';
    const authKey = 'Optional, empty signs in by browser';

    for (final (title, text, hint) in [
      (
        'Device name',
        'Optional, empty uses mi-11',
        'Optional, empty uses mi-11',
      ),
      ('Control server', controlServer, controlServer),
      ('Auth key', authKey, 'Optional'),
    ]) {
      expect(find.text(text), findsOneWidget);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(hintOfDialog(tester), hint);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }

    container
        .read(tailscaleSettingProvider.notifier)
        .update(
          (state) => state.copyWith(
            hostname: 'laptop',
            controlUrl: 'https://hs.example.com',
            authKey: 'secret',
          ),
        );
    await tester.pumpAndSettle();

    expect(find.text('laptop'), findsOneWidget);
    expect(find.text('https://hs.example.com'), findsOneWidget);
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.textContaining('empty uses'), findsNothing);
    expect(find.text(authKey), findsNothing);
  });

  testWidgets('signing out says when the saved auth key stops being used', (
    tester,
  ) async {
    final container = await pumpView(
      tester,
      overrides: [
        coreHandlerProvider.overrideWithValue(coreMocks().controller),
        tailnetPhaseProvider.overrideWithValue(TailnetPhase.connected),
      ],
    );

    for (final (authKey, ephemeral, told) in [
      ('', false, false),
      ('secret', false, true),
      ('secret', true, false),
    ]) {
      container
          .read(tailscaleSettingProvider.notifier)
          .update(
            (state) => state.copyWith(authKey: authKey, ephemeral: ephemeral),
          );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('leaves the tailnet', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('auth key won’t be used', findRichText: true),
        told ? findsOneWidget : findsNothing,
        reason: 'authKey "$authKey", ephemeral $ephemeral',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Android coexistence can hand the VPN to the Tailscale app', (
    tester,
  ) async {
    final container = await pumpView(tester);
    expect(find.text('Android VPN coexistence'), findsOneWidget);
    expect(container.read(vpnSettingProvider).enable, isTrue);

    await tester.tap(find.text('Tailscale app as VPN'));
    await tester.pumpAndSettle();

    expect(container.read(vpnSettingProvider).enable, isFalse);
    expect(container.read(tailscaleSettingProvider).enable, isFalse);

    await tester.tap(find.text('FlClash as VPN (recommended)'));
    await tester.pumpAndSettle();

    expect(container.read(vpnSettingProvider).enable, isTrue);
    expect(container.read(tailscaleSettingProvider).enable, isTrue);
  });

  testWidgets('desktop coexistence can hand the tailnet to the Tailscale app', (
    tester,
  ) async {
    final container = await pumpView(tester, isAndroid: false);
    expect(find.text('Desktop Tailscale'), findsOneWidget);
    expect(find.text('Android VPN coexistence'), findsNothing);

    await tester.tap(find.text('Tailscale app'));
    await tester.pumpAndSettle();

    expect(container.read(tailscaleSettingProvider).enable, isFalse);
    expect(container.read(tailscaleSettingProvider).bypassTraffic, isTrue);

    await tester.tap(find.text('FlClash joins the tailnet'));
    await tester.pumpAndSettle();

    expect(container.read(tailscaleSettingProvider).enable, isTrue);
    expect(container.read(tailscaleSettingProvider).bypassTraffic, isFalse);
  });

  testWidgets('an API token can mint and save an auth key', (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _AuthKeyAdapter();
    final previous = tailscaleApiDio;
    tailscaleApiDio = () => dio;
    addTearDown(() => tailscaleApiDio = previous);

    final container = await pumpView(tester);
    await tester.tap(find.text('Add API access token'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'tskey-api-test');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(
      container.read(tailscaleSettingProvider).apiAccessToken,
      'tskey-api-test',
    );
    expect(find.text('API access token saved'), findsOneWidget);

    await tester.tap(find.text('Generate auth key from API token'));
    await tester.pumpAndSettle();

    expect(
      container.read(tailscaleSettingProvider).authKey,
      'tskey-auth-minted',
    );
    expect(find.text('••••••••'), findsOneWidget);
  });
}

class _AuthKeyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode({'key': 'tskey-auth-minted', 'id': 'k1'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
