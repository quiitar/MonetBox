import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/widgets/home_connection_notices.dart';
import 'package:lxbox/screens/home/widgets/connection_tools.dart';

class _Controller extends HomeController {
  HomeState current = HomeState();
  int stops = 0, reconnects = 0;
  @override
  HomeState get state => current;
  void publish(HomeState next) {
    current = next;
    notifyListeners();
  }

  @override
  Future<bool> stop() async {
    stops++;
    return true;
  }

  @override
  Future<void> reconnect() async {
    reconnects++;
  }
}

class _CleanSub extends SubscriptionController {
  @override
  bool get configDirtyVisible => false;
}

HomeState _connected(DateTime since) => HomeState(
  tunnel: TunnelStatus.connected,
  configChangedNeedRestart: true,
  connectedSince: since,
  traffic: const TrafficSnapshot(activeConnections: 5),
);

void main() {
  for (final replaced in [true, false]) {
    testWidgets(
      'restart banner only stops the confirmed session (replaced=$replaced)',
      (t) async {
        final h = _Controller();
        final sub = _CleanSub();
        addTearDown(h.dispose);
        addTearDown(sub.dispose);
        h.publish(_connected(DateTime(2026, 1, 1)));
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: h,
                builder: (_, __) => HomeConnectionNotices(
                  controller: h,
                  subController: sub,
                  state: h.state,
                  onRebuild: () async {},
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Config changed — restart VPN to apply'));
        await t.pumpAndSettle();
        expect(find.text('Stop VPN?'), findsOneWidget);
        if (replaced) {
          h.publish(HomeState(tunnel: TunnelStatus.disconnected));
          // Both notifications may happen before any widget frame.
          h.publish(_connected(DateTime(2026, 1, 2)));
          await t.pump();
        }
        await t.tap(find.widgetWithText(FilledButton, 'Disconnect'));
        await t.pumpAndSettle();
        expect(h.stops, replaced ? 0 : 1);
      },
    );
  }
  for (final up in [false, true]) {
    for (final replacement in [false, true]) {
      testWidgets(
        'Connection tools preserves shown operation (up=$up replacement=$replacement)',
        (t) async {
          final h = _Controller();
          addTearDown(h.dispose);
          var starts = 0, rebuildReconnects = 0;
          h.publish(up ? _connected(DateTime(2026, 1, 1)) : HomeState());
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: h,
                  builder: (_, __) => ConnectionTools(
                    controller: h,
                    state: h.state,
                    busy: false,
                    onStart: () async {
                      starts++;
                    },
                    onRebuild: () async {},
                    onRebuildConnect: () async {
                      rebuildReconnects++;
                    },
                    onRebuildReconnect: () async {
                      rebuildReconnects++;
                    },
                    onPing: null,
                  ),
                ),
              ),
            ),
          );
          final action = up ? 'Reconnect' : 'Connect';
          await t.tap(find.byTooltip('Connection tools'));
          await t.pumpAndSettle();
          expect(find.text(action), findsOneWidget);
          if (replacement) {
            if (up) h.publish(HomeState());
            h.publish(_connected(DateTime(2026, 1, 2)));
            await t.pump();
          }
          await t.tap(find.text(action));
          await t.pumpAndSettle();
          expect(starts, !replacement && !up ? 1 : 0);
          expect(h.reconnects, !replacement && up ? 1 : 0);
          expect(rebuildReconnects, 0);
        },
      );
    }
  }

  testWidgets('stale rebuild + connect does not become rebuild + reconnect', (
    t,
  ) async {
    final h = _Controller();
    addTearDown(h.dispose);
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConnectionTools(
            controller: h,
            state: h.state,
            busy: false,
            onStart: () async {},
            onRebuild: () async {},
            onRebuildConnect: () async {
              calls++;
            },
            onRebuildReconnect: () async {
              calls++;
            },
            onPing: null,
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Connection tools'));
    await t.pumpAndSettle();
    h.publish(_connected(DateTime(2026, 1, 1)));
    await t.tap(find.text('Rebuild config + connect'));
    await t.pumpAndSettle();
    expect(calls, 0);
  });
}
