// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/services/haptic_service.dart';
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
  const statusEvents = MethodChannel('com.leadaxe.lxbox/status_events');
  const ccGroups = MethodChannel('lxbox/cc/groups');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  late HomeController controller;
  late Future<Object?> Function() getStatus;

  TunnelStatusEvent event(TunnelStatus status) => TunnelStatusEvent(
    status: status,
    raw: switch (status) {
      TunnelStatus.connected => 'Started',
      TunnelStatus.connecting => 'Starting',
      TunnelStatus.disconnected => 'Stopped',
      _ => status.name,
    },
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('resume_vpn_status_');
    PathProviderPlatform.instance = _PathProvider(temp.path);
    HapticService.I.enabled = false;
    getStatus = () async => null;
    for (final channel in [methods, ccStatus, ccGroups, statusEvents]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getVpnStatus') return await getStatus();
        if (call.method == 'forceStopVPN') return true;
        return null;
      });
    }
    controller = HomeController();
  });
  tearDown(() async {
    controller.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    for (final channel in [methods, ccStatus, ccGroups, statusEvents]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('missing resume status does not invent a disconnected state', () {
    fakeAsync((clock) {
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.connected);
      controller.onAppPaused();
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
    });
  });

  test('a real stopped status still reconciles on resume', () {
    fakeAsync((clock) {
      getStatus = () async => {'status': 'Stopped', 'revoked': false};
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.disconnected);
    });
  });

  test('a delayed resume pull does not overwrite a newer status push', () {
    fakeAsync((clock) {
      final reply = Completer<Object?>();
      getStatus = () => reply.future;
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
      controller.debugHandleStatusEvent(event(TunnelStatus.connecting));
      reply.complete({'status': 'Started', 'revoked': false});
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.connecting);
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
    });
  });

  test('resume pull timing out does not report a stopped VPN', () {
    fakeAsync((clock) {
      final reply = Completer<Object?>();
      getStatus = () => reply.future;
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.elapse(const Duration(milliseconds: 3100));
      expect(controller.state.tunnel, TunnelStatus.connected);
      reply.complete(null);
      controller.onAppPaused();
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
    });
  });

  test('an old resume pull is ignored after another pause/resume cycle', () {
    fakeAsync((clock) {
      final old = Completer<Object?>();
      var calls = 0;
      getStatus = () async => ++calls == 1
          ? await old.future
          : {'status': 'Started', 'revoked': false};
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      old.complete({'status': 'Stopped', 'revoked': false});
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.connected);
      controller.onAppPaused();
      controller.debugHandleStatusEvent(event(TunnelStatus.disconnected));
    });
  });

  test('timeout-driven tunnel down invalidates an outstanding resume pull', () {
    fakeAsync((clock) {
      final reply = Completer<Object?>();
      getStatus = () => reply.future;
      controller.debugSetTransientTimeouts(connectingMs: 1000);
      controller.debugHandleStatusEvent(event(TunnelStatus.connecting));
      controller.onAppResumed();
      clock.elapse(const Duration(milliseconds: 1100));
      expect(controller.state.tunnel, TunnelStatus.disconnected);
      reply.complete({'status': 'Starting'});
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.disconnected);
    });
  });

  test('malformed push cannot supersede a later known status response', () {
    fakeAsync((clock) {
      final reply = Completer<Object?>();
      getStatus = () => reply.future;
      controller.debugHandleStatusEvent(event(TunnelStatus.connected));
      controller.onAppPaused();
      controller.onAppResumed();
      clock.flushMicrotasks();
      controller.debugHandleStatusEvent(event(TunnelStatus.unknown));
      expect(controller.state.tunnel, TunnelStatus.connected);
      reply.complete({'status': 'Stopped', 'revoked': false});
      clock.flushMicrotasks();
      expect(controller.state.tunnel, TunnelStatus.disconnected);
    });
  });
}
