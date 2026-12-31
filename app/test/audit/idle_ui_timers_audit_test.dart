import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/connections_screen.dart';
import 'package:lxbox/screens/live_events_tab.dart';
import 'package:lxbox/services/traffic_profiler.dart';
import 'package:lxbox/vpn/platform_channels.dart';

// Count only periodic callbacks originating at the screen under test. The
// underlying timer stays in the test binding's fake clock and is cancellable.
class _PeriodicSpy {
  _PeriodicSpy(this.sourceFile);

  final String sourceFile;
  int callbacks = 0;

  ZoneSpecification get zone => ZoneSpecification(
    createPeriodicTimer: (self, parent, zone, duration, callback) {
      if (!StackTrace.current.toString().contains(sourceFile)) {
        return parent.createPeriodicTimer(zone, duration, callback);
      }
      return parent.createPeriodicTimer(zone, duration, (timer) {
        callbacks++;
        callback(timer);
      });
    },
  );

  Future<int> measure(WidgetTester tester) async {
    var clockTicks = 0;
    final before = callbacks;
    final control = Timer.periodic(
      const Duration(seconds: 1),
      (_) => clockTicks++,
    );
    try {
      await tester.pump(const Duration(seconds: 5));
    } finally {
      control.cancel();
    }
    expect(clockTicks, 5);
    return callbacks - before;
  }
}

void main() {
  testWidgets('connection expiry clock needs visible expirable history', (
    tester,
  ) async {
    const channel = MethodChannel(PlatformChannels.ccConnections);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    final spy = _PeriodicSpy('connections_screen.dart');
    final visible = ValueNotifier(true);
    final counts = <int>[];

    try {
      await runZoned(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: visible,
                builder: (_, enabled, child) =>
                    TickerMode(enabled: enabled, child: child!),
                child: const ConnectionsView(),
              ),
            ),
          ),
        );
        await tester.pump();
        counts.add(await spy.measure(tester)); // empty foreground
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        counts.add(await spy.measure(tester)); // empty background
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        final now = DateTime.now().millisecondsSinceEpoch;
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeSuccessEnvelope([
            {
              'id': 'timer-fixture',
              'network': 'tcp',
              'domain': 'timer-fixture.example',
              'destination': 'timer-fixture.example:443',
              'createdAt': now - 1000,
              'closedAt': now,
            },
          ]),
          null,
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.textContaining('timer-fixture.example'),
          findsWidgets,
          reason: 'real closed history fixture is visible',
        );
        counts.add(
          await spy.measure(tester),
        ); // expirable closed history in foreground

        visible.value = false;
        await tester.pump();
        counts.add(await spy.measure(tester)); // retained but hidden UI
        visible.value = true;
        await tester.pump();
        counts.add(await spy.measure(tester)); // resumed UI with history

        await tester.tap(find.byIcon(Icons.history));
        await tester.pump();
        expect(find.byIcon(Icons.history_toggle_off), findsOneWidget);
        expect(
          find.textContaining('timer-fixture.example'),
          findsWidgets,
          reason: 'accumulate keeps recorded history',
        );
        counts.add(
          await spy.measure(tester),
        ); // accumulate: history does not expire
        debugPrint('audit expiry clock callbacks: $counts');
      }, zoneSpecification: spy.zone);
      expect(
        counts,
        [0, 0, 5, 0, 5, 0],
        reason:
            'empty foreground/background, history, hidden, visible, accumulate',
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      visible.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  testWidgets('recording clock runs only while recording and visible', (
    tester,
  ) async {
    final profiler = TrafficProfiler.I;
    expect(profiler.isGlobalRecording, isFalse);
    final messenger = tester.binding.defaultBinaryMessenger;
    const channels = [
      MethodChannel(PlatformChannels.methods),
      MethodChannel(PlatformChannels.ccConnections),
      MethodChannel(PlatformChannels.ccDns),
    ];
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
    }
    final spy = _PeriodicSpy('live_events_tab.dart');
    final visible = ValueNotifier(true);
    final counts = <int>[];

    try {
      await runZoned(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: visible,
                builder: (_, enabled, child) =>
                    TickerMode(enabled: enabled, child: child!),
                child: const LiveEventsTab(),
              ),
            ),
          ),
        );
        await tester.pump();
        counts.add(await spy.measure(tester)); // idle

        profiler.startGlobalRecording(); // all platform calls are mocked
        await tester.pump();
        final startedAt = profiler.globalRecordingStartedAt;
        expect(startedAt, isNotNull);
        counts.add(await spy.measure(tester)); // recording in foreground

        visible.value = false;
        await tester.pump();
        counts.add(await spy.measure(tester)); // retained but hidden UI
        expect(profiler.isGlobalRecording, isTrue);
        visible.value = true;
        await tester.pump();
        counts.add(await spy.measure(tester)); // visible again

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        counts.add(
          await spy.measure(tester),
        ); // recording continues, display clock sleeps
        expect(profiler.isGlobalRecording, isTrue);
        expect(profiler.globalRecordingStartedAt, startedAt);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        counts.add(await spy.measure(tester)); // display clock resumes
        expect(profiler.globalRecordingStartedAt, startedAt);

        profiler.stopGlobalRecording();
        await tester.pump();
        counts.add(await spy.measure(tester)); // stopped
        debugPrint('audit recording clock callbacks: $counts');
      }, zoneSpecification: spy.zone);
      expect(counts, [
        0,
        5,
        0,
        5,
        0,
        5,
        0,
      ], reason: 'idle, active, hidden, visible, background, resumed, stopped');
    } finally {
      profiler.stopGlobalRecording();
      await tester.pumpWidget(const SizedBox());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      visible.dispose();
      for (final channel in channels) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    }
  });
}
