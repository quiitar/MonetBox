import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/tunnel_action_intent.dart';
import 'package:lxbox/screens/home/widgets/connection_tools.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';

class _Controller extends HomeController {
  HomeState current = HomeState();
  @override
  HomeState get state => current;

  void publish(HomeState next) {
    current = next;
    notifyListeners();
  }
}

Widget _tabs({VoidCallback? onLongPress}) {
  var selected = 0;
  return MaterialApp(
    home: StatefulBuilder(
      builder: (context, setState) => ExpressiveHomeTabs(
        selectedIndex: selected,
        onSelect: (next) => setState(() => selected = next),
        pages: [
          Center(
            child: ElevatedButton(
              onPressed: () {},
              onLongPress: onLongPress,
              child: const Text('Hold action'),
            ),
          ),
          const SizedBox(),
          const SizedBox(),
          const SizedBox(),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('a held action cannot survive switching away and back', (
    tester,
  ) async {
    var held = 0;
    await tester.pumpWidget(_tabs(onLongPress: () => held++));
    await tester.pumpAndSettle();
    final press = await tester.startGesture(
      tester.getCenter(find.text('Hold action')),
      pointer: 1,
    );
    await tester.tap(find.byKey(const ValueKey('home-tab-3')), pointer: 2);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('home-tab-0')), pointer: 3);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    expect(held, 0);
    await press.up();
    // A genuinely new gesture remains usable on the same restored page.
    await tester.longPress(find.text('Hold action'));
    expect(held, 1);
  });

  testWidgets(
    'a queued obsolete exit hint does not dismiss an unrelated notice',
    (tester) async {
      await tester.pumpWidget(_tabs());
      await tester.pumpAndSettle();
      final messenger = ScaffoldMessenger.of(
        tester.element(find.byKey(const ValueKey('home-floating-dock'))),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('previous notice'),
          duration: Duration(seconds: 10),
        ),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pump();
      // The exit hint is queued behind the previous notice's dismissal.
      await tester.tap(find.byKey(const ValueKey('home-tab-3')));
      await tester.pump();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('unrelated notice'),
          duration: Duration(seconds: 10),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Press back again to exit'), findsNothing);
      expect(find.text('unrelated notice'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('exit hint dismisses exactly once with accessible navigation', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          accessibleNavigation: true,
          disableAnimations: true,
        );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_tabs());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Press back again to exit'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-tab-3')));
    await tester.pumpAndSettle();
    expect(find.text('Press back again to exit'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'observed uptime correction retains intent but a full cycle does not',
    (tester) async {
      final controller = _Controller();
      addTearDown(controller.dispose);
      final since = DateTime(2026, 1, 1);
      controller.publish(
        HomeState(tunnel: TunnelStatus.connected, connectedSince: since),
      );
      final intent = TunnelActionIntent(controller, controller.state);
      addTearDown(intent.dispose);
      expect(intent.canReconnect, isTrue);
      final corrected = since.subtract(const Duration(hours: 1));
      controller.publish(
        HomeState(tunnel: TunnelStatus.connected, connectedSince: corrected),
      );
      expect(intent.canReconnect, isTrue);
      controller.publish(HomeState(tunnel: TunnelStatus.disconnected));
      controller.publish(
        HomeState(tunnel: TunnelStatus.connected, connectedSince: corrected),
      );
      // The status and even the recorded start time match, but the
      // notifications identify another session.
      expect(intent.canReconnect, isFalse);
    },
  );

  for (final connected in [false, true]) {
    testWidgets(
      'a valid rebuild selects the explicit action (connected=$connected)',
      (tester) async {
        final controller = _Controller();
        addTearDown(controller.dispose);
        controller.publish(
          HomeState(
            tunnel: connected
                ? TunnelStatus.connected
                : TunnelStatus.disconnected,
          ),
        );
        var starts = 0, reconnects = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ConnectionTools(
                controller: controller,
                state: controller.state,
                busy: false,
                onRebuild: () async {},
                onStart: () async {},
                onRebuildConnect: () async {
                  starts++;
                },
                onRebuildReconnect: () async {
                  reconnects++;
                },
                onPing: null,
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Connection tools'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            connected
                ? 'Rebuild config + reconnect'
                : 'Rebuild config + connect',
          ),
        );
        await tester.pumpAndSettle();
        expect(starts, connected ? 0 : 1);
        expect(reconnects, connected ? 1 : 0);
      },
    );
  }
}
