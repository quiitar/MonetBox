// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/settings_storage.dart';

import '../storage_migration/golden_harness.dart';
import 'test_globals.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  captureTestGlobals();

  test('file boundary drops writes abandoned in an earlier fake-async zone',
      () async {
    final box = await StorageSandbox.create();
    addTearDown(box.dispose);
    await SettingsStorage.setVar('log_level', 'warn', flush: false);

    // Widget disposal can start a save without awaiting it. In this zone the
    // path-provider response and all later I/O continuations are never pumped.
    // The test runner doesn't execute that fake zone again.
    fakeAsync((_) {
      unawaited(SettingsStorage.flushToDisk());
      expect(SettingsStorage.hasPendingIoForTesting, isTrue);
    });

    // Cache invalidation within a live test must not forget active writes.
    SettingsStorage.resetCacheForTesting();
    expect(SettingsStorage.hasPendingIoForTesting, isTrue);

    // Between whole test files the bundle simulates a fresh Dart isolate.
    resetTestGlobals();
    expect(SettingsStorage.hasPendingIoForTesting, isFalse);

    // The next file can perform a real scene swap without waiting on the old
    // zone's future; release the barrier even if an assertion fails.
    try {
      await SettingsStorage.holdWritesForSceneSwap();
    } finally {
      SettingsStorage.releaseWritesAfterSceneSwap(dropCache: true);
    }
  });
}
