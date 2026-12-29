import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/usage_stats/usage_sender.dart';

// Real disk store, only schedule a pending earlier operation before it writes.
class _GateStore extends UsageStatsStore {
  _GateStore(super.dir);
  bool holdNext = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<bool> compareAndSwap(String? expected, UsageStatsState s) async {
    if (holdNext) {
      holdNext = false;
      entered.complete();
      await release.future;
    }
    return super.compareAndSwap(expected, s);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'disabling sharing is not reverted by an in-flight earlier setting write',
    () async {
      final dir = await Directory.systemTemp.createTemp('usage-consent-audit-');
      try {
        final store = _GateStore(dir);
        final sender = UsageSender(
          store: () async => store,
          checkOnChange: false,
        );
        await sender.setShare(true);
        final before = await store.read();
        expect(before.share, true);
        expect(before.id, isNotNull);
        // User changes routing protection, then immediately opts out. Earlier
        // write is delayed by disk scheduling; later opt-out completes first.
        store.holdNext = true;
        final earlierRouting = sender.setOnlyTunnel(false);
        await store.entered.future;
        await sender.setShare(false);
        expect((await store.read()).share, false);
        expect((await store.read()).id, isNull);
        store.release.complete();
        await earlierRouting;
        final result = await store.read();
        expect(
          result.share,
          false,
          reason:
              'older routing setting must not undo newer withdrawal of consent',
        );
        expect(
          result.id,
          isNull,
          reason: 'withdrawal must keep anonymous ID deleted',
        );
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
  test('an unavailable Android state transaction never falls back to blind local write', () async {
    final dir = await Directory.systemTemp.createTemp(
      'usage-native-unavailable-',
    );
    const channel = MethodChannel(PlatformChannels.bgUpdate);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'TEST_UNAVAILABLE'),
    );
    try {
      final store = UsageStatsStore(dir, nativeCas: true);
      await expectLater(
        store.write(const UsageStatsState(share: true, id: 'synthetic')),
        throwsA(isA<PlatformException>()),
      );
      expect(store.file.existsSync(), false);
      expect((await store.read()).share, false);
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      await dir.delete(recursive: true);
    }
  });
  test('unavailable store does not acknowledge withdrawal as successfully committed', () async {
    final sender = UsageSender(
      store: () async => null,
      checkOnChange: false,
      claim: (_) async => true,
      release: (_) async {},
      schedule: (_, _, _) async {},
    );
    await expectLater(sender.setShare(false), throwsStateError);
    expect((await sender.state()).share, false);
    expect(await sender.check(), UsageCheck.off);
  });
}
