import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/tunnel_status.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  testWidgets('VPN hero fits 320dp / 1.7× and idles only at rest', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var presses = 0;
    Widget harness(TunnelStatus status, {bool reduced = false}) {
      final busy =
          status == TunnelStatus.connecting || status == TunnelStatus.stopping;
      return MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: reduced,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: ExpressiveVpnButton(
              active: status == TunnelStatus.connected,
              transitioning: busy,
              disconnecting: status == TunnelStatus.stopping,
              label: status.label(),
              icon: status.isUp ? Icons.shield : Icons.power_settings_new,
              onPressed: busy ? null : () => presses++,
            ),
          ),
        ),
      );
    }

    final hero = find.byKey(const ValueKey('expressive-vpn-button'));
    await tester.pumpWidget(harness(TunnelStatus.disconnected));
    expect(tester.getSize(hero).width, inInclusiveRange(170, 200));
    expect(tester.getSize(hero).height, tester.getSize(hero).width);
    final motion = find.byKey(const ValueKey('vpn-hero-motion-transform'));
    double scale() => tester.widget<Transform>(motion).transform.storage[0];
    final gesture = await tester.startGesture(tester.getCenter(hero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(scale(), lessThan(.99));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, .01));
    expect(presses, 1);

    await tester.pumpWidget(harness(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
    final beforeConfirmation = scale();
    await tester.pumpWidget(harness(TunnelStatus.connected));
    expect(
      scale(),
      closeTo(beforeConfirmation, .015),
      reason:
          'Confirmation should inject velocity, not jump to a larger scale.',
    );

    for (final status in [
      TunnelStatus.connected,
      TunnelStatus.stopping,
      TunnelStatus.disconnected,
    ]) {
      await tester.pumpWidget(harness(status));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(find.text(status.label()), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(harness(TunnelStatus.connecting, reduced: true));
    expect(await tester.pumpAndSettle(), lessThanOrEqualTo(2));
    await tester.tap(hero);
    expect(presses, 1);
    expect(tester.takeException(), isNull);
  });
}
