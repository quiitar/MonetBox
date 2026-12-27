import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_consent.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';
import 'package:lxbox/ui/theme/theme_feedback_runtime.dart';
import 'package:lxbox/vpn/platform_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(PlatformChannels.themeFeedback);
  final calls = <MethodCall>[];
  Completer<Map<String, Object?>>? heldPrepare;
  bool rejectPrepare = false;
  const capabilities = {
    'soundSupported': true,
    'hapticSupported': true,
    'systemSoundEnabled': true,
    'systemHapticEnabled': true,
    'audibleSoundVolume': true,
    'dndClear': true,
    'ringer': 'normal',
  };
  setUp(() {
    calls.clear();
    heldPrepare = null;
    rejectPrepare = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'capabilities') return capabilities;
          if (call.method == 'prepare') {
            if (heldPrepare case final pending?) return pending.future;
            if (rejectPrepare) return {'status': 'failed'};
            return {
              'status': 'ready',
              'elapsedMs': 100,
              'capabilities': capabilities,
            };
          }
          if (call.method == 'play') {
            return {'sound': 'played', 'haptic': 'played'};
          }
          return {'status': 'ready'};
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('explicit audition only; route change and pause revoke preview', (
    tester,
  ) async {
    final runtime = ThemeFeedbackRuntime(
      localState: () => ThemeFeedbackLocalState.defaults,
      legacyHapticEnabled: () => true,
      foreground: true,
    );
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        navigatorObservers: [runtime.navigatorObserver],
        home: const Scaffold(body: Text('Main')),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.where((e) => e.method == 'play'), isEmpty);
    expect(calls.where((e) => e.method == 'prepare'), isEmpty);
    final cue = ThemeFeedbackCue(
      sound: ThemeFeedbackSound.builtIn(
        ThemeFeedbackEarcon.tick,
        volumePermille: 700,
      ),
    );
    await runtime.prepare(clips: const {});
    expect(calls.where((e) => e.method == 'play'), isEmpty);
    final first = await runtime.audition(cue: cue, clips: const {});
    expect(first.output.sound, ThemeFeedbackChannelResult.played);
    expect(calls.where((e) => e.method == 'play'), hasLength(1));
    final firstGeneration = runtime.dispatcher.generation;
    runtime.surfaceChanged(tester.element(find.text('Main')));
    expect(runtime.dispatcher.generation, greaterThan(firstGeneration));
    expect(runtime.dispatcher.session.previewToken, isNull);
    await runtime.prepare(clips: const {});
    expect(runtime.dispatcher.session.previewToken, isNotNull);
    final beforeScene = runtime.dispatcher.generation;
    runtime.sceneChanged();
    expect(runtime.dispatcher.generation, greaterThan(beforeScene));
    expect(runtime.dispatcher.session.previewToken, isNull);
    await runtime.prepare(clips: const {});
    final oldGeneration = runtime.dispatcher.generation;
    navKey.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('New'))),
    );
    await tester.pumpAndSettle();
    expect(runtime.dispatcher.generation, greaterThan(oldGeneration));
    expect(runtime.dispatcher.session.previewToken, isNull);
    runtime.setForeground(false);
    final paused = await runtime.audition(cue: cue, clips: const {});
    expect(paused.status, ThemeFeedbackDispatchStatus.stale);
    expect(calls.where((e) => e.method == 'play'), hasLength(1));
    runtime.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'real same-true resume revokes draft and needs fresh explicit warmup without autoplay',
    (tester) async {
      final runtime = ThemeFeedbackRuntime(
        localState: () => ThemeFeedbackLocalState.defaults,
        legacyHapticEnabled: () => true,
        foreground: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [runtime.navigatorObserver],
          home: const Scaffold(body: Text('Main')),
        ),
      );
      await tester.pumpAndSettle();
      // Startup can report a real resumed lifecycle after the optimistic
      // null state. Legacy-only still must not load a native sound bank.
      runtime.setForeground(true);
      await tester.pumpAndSettle();
      expect(calls.where((e) => e.method == 'prepare'), isEmpty);
      await runtime.prepare(clips: const {});
      final oldGeneration = runtime.dispatcher.generation;
      final oldPreview = runtime.dispatcher.session.previewToken;
      expect(oldPreview, isNotNull);
      final priorPrepares = calls.where((e) => e.method == 'prepare').length;
      expect(priorPrepares, greaterThan(0));
      // Simulate native onPause/onResume with the intermediate Dart inactive
      // event missed; the actual resumed callback has the same foreground bool.
      runtime.setForeground(true);
      await tester.pumpAndSettle();
      expect(runtime.dispatcher.generation, greaterThan(oldGeneration));
      expect(runtime.dispatcher.session.previewToken, isNull);
      expect(
        calls.where((e) => e.method == 'prepare'),
        hasLength(priorPrepares),
      );
      expect(calls.where((e) => e.method == 'play'), isEmpty);
      await runtime.prepare(clips: const {});
      expect(runtime.dispatcher.session.previewToken, isNot(oldPreview));
      expect(runtime.dispatcher.session.previewToken, isNotNull);
      final prepares = calls.where((e) => e.method == 'prepare').toList();
      expect(prepares.length, greaterThan(priorPrepares));
      expect(prepares.last.arguments['generation'], greaterThan(oldGeneration));
      expect(calls.where((e) => e.method == 'play'), isEmpty);
      final result = await runtime.audition(
        cue: ThemeFeedbackCue(
          sound: ThemeFeedbackSound.builtIn(
            ThemeFeedbackEarcon.tick,
            volumePermille: 500,
          ),
        ),
        clips: const {},
      );
      expect(result.output.sound, ThemeFeedbackChannelResult.played);
      expect(calls.where((e) => e.method == 'play'), hasLength(1));
      runtime.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'slow audition has a hard deadline; failed preparation never retries on ordinary input',
    (tester) async {
      final runtime = ThemeFeedbackRuntime(
        localState: () => ThemeFeedbackLocalState.defaults,
        legacyHapticEnabled: () => true,
        foreground: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [runtime.navigatorObserver],
          home: const Scaffold(body: Text('Main')),
        ),
      );
      await tester.pumpAndSettle();
      final cue = ThemeFeedbackCue(
        sound: ThemeFeedbackSound.builtIn(
          ThemeFeedbackEarcon.tick,
          volumePermille: 700,
        ),
      );
      final native = Completer<Map<String, Object?>>();
      heldPrepare = native;
      final pending = runtime.audition(cue: cue, clips: const {});
      await tester.pump(const Duration(milliseconds: 220));
      expect((await pending).status, ThemeFeedbackDispatchStatus.stale);
      expect(calls.where((e) => e.method == 'play'), isEmpty);
      heldPrepare = null;
      rejectPrepare = true;
      native.complete({'status': 'failed'});
      await tester.pump();
      final prepares = calls.where((e) => e.method == 'prepare').length;
      for (var i = 0; i < 3; i++) {
        runtime.refresh(tester.element(find.text('Main')));
        await tester.pump();
      }
      // Capability refresh can legitimately advance generation once, but it
      // must not repeatedly try a failed load for each ordinary tap.
      expect(
        calls.where((e) => e.method == 'prepare').length,
        lessThanOrEqualTo(prepares + 1),
      );
      expect(calls.where((e) => e.method == 'play'), isEmpty);
      rejectPrepare = false;
      await runtime.prepare(clips: const {});
      expect(calls.where((e) => e.method == 'play'), isEmpty);
      runtime.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
