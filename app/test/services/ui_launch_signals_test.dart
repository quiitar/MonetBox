import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/ui_launch_signals.dart';

void main() {
  testWidgets('only the native pendingLink signal wakes Dart listeners', (
    tester,
  ) async {
    var wakeups = 0;
    final subscription = UiLaunchSignals.instance.links.listen((_) {
      wakeups++;
    });
    addTearDown(subscription.cancel);

    Future<void> fromNative(String method) async {
      final data = const StandardMethodCodec().encodeMethodCall(
        MethodCall(method),
      );
      // Keep the Kotlin wire name independent of the Dart constant under test.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'com.leadaxe.lxbox/ui_launch',
        data,
        (_) {},
      );
      await tester.pump();
    }

    await fromNative('unrelatedMethod');
    expect(wakeups, 0);
    await fromNative('pendingLink');
    expect(wakeups, 1);
    await fromNative('pendingLink');
    expect(wakeups, 2);
  });
}
