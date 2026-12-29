// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/services/probe/probe_lifecycle.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('com.leadaxe.lxbox/methods');
  const ccStatus = MethodChannel('lxbox/cc/status');
  const ccGroups = MethodChannel('lxbox/cc/groups');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  late HomeController controller;
  late Future<Object?> Function() forceStop;
  late int forceCalls;

  TunnelStatusEvent event(TunnelStatus status) => TunnelStatusEvent(
    status: status,
    raw: switch (status) {
      TunnelStatus.connecting => 'Starting',
      TunnelStatus.stopping => 'Stopping',
      TunnelStatus.disconnected => 'Stopped',
      _ => status.name,
    },
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp(
      'transient_timeout_lifecycle_',
    );
    PathProviderPlatform.instance = _PathProvider(temp.path);
    HapticService.I.enabled = false;
    ProbeLifecycle.I.haltAll();
    forceCalls = 0;
    forceStop = () async => true;
    for (final channel in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'forceStopVPN') {
          forceCalls++;
          return await forceStop();
        }
        return null;
      });
    }
    controller = HomeController();
  });
  tearDown(() async {
    controller.dispose();
    ProbeLifecycle.I.haltAll();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    for (final channel in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('synthetic timeout down cancels probes before late native Stopped', () {
    fakeAsync((clock) {
      controller.debugSetTransientTimeouts(stoppingMs: 2000);
      controller.debugHandleStatusEvent(event(TunnelStatus.connecting));
      var cancellations = 0;
      ProbeLifecycle.I.register(() => cancellations++);
      controller.debugHandleStatusEvent(event(TunnelStatus.stopping));
      clock.elapse(const Duration(milliseconds: 2100));
      expect(forceCalls, 1);
      expect(controller.state.tunnel, TunnelStatus.disconnected);
      expect(
        cancellations,
        1,
        reason: 'synthesized tunnel-down must cancel active probes',
      );
      expect(ProbeLifecycle.I.isProbing, isFalse);
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
      expect(
        cancellations,
        1,
        reason: 'late native Stopped must be idempotent',
      );
    });
  });

  test('old force-stop reply cannot disconnect a newer starting attempt', () {
    fakeAsync((clock) {
      final oldReply = Completer<Object?>();
      forceStop = () => oldReply.future;
      controller.debugSetTransientTimeouts(connectingMs: 2000);
      controller.debugHandleStatusEvent(event(TunnelStatus.connecting));
      clock.elapse(const Duration(milliseconds: 2100));
      expect(forceCalls, 1);
      // Native Stopped arrives before its MethodChannel reply; the next start
      // is legitimate and is now waiting within its own deadline.
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
      controller.debugHandleStatusEvent(event(TunnelStatus.connecting));
      var cancelled = false;
      ProbeLifecycle.I.register(() => cancelled = true);
      oldReply.complete(true);
      clock.flushMicrotasks();
      expect(
        controller.state.tunnel,
        TunnelStatus.connecting,
        reason:
            'an old force-stop reply cannot synthesize down for a new attempt',
      );
      expect(cancelled, isFalse, reason: 'do not tear down the new session');
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
      expect(cancelled, isTrue);
    });
  });
  test('unconfirmed force stop leaves state stopping', () {
    fakeAsync((clock) {
      forceStop = () async => false;
      controller.debugSetTransientTimeouts(stoppingMs: 2000);
      controller.debugHandleStatusEvent(event(TunnelStatus.stopping));
      clock.elapse(const Duration(milliseconds: 2100));
      expect(forceCalls, 1);
      expect(controller.state.tunnel, TunnelStatus.stopping);
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
      expect(controller.state.tunnel, TunnelStatus.disconnected);
    });
  });

}
