import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/diagnostics/speed_tester.dart';
import 'package:lxbox/vpn/platform_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('historical closed connection is not the measured route', () async {
    const channel = EventChannel(PlatformChannels.ccConnections);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockStreamHandler(channel, MockStreamHandler.inline(
      onListen: (_, events) => events.success([
        {
          'id': 'old',
          'domain': 'speed.cloudflare.com',
          'destination': 'speed.cloudflare.com:443',
          'outbound': 'old-route',
          'packageName': PlatformChannels.packageName,
          'createdAt': 1000,
          'closedAt': 2000,
        },
      ]),
      onCancel: (_) {},
    ));
    final route = SpeedTestRoute();
    addTearDown(() {
      route.stop();
      messenger.setMockStreamHandler(channel, null);
    });
    route.start('https://speed.cloudflare.com/__down', vpnUp: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(route.observed, isNull);
  });
}
