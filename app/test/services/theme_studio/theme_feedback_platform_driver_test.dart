import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/services/theme_studio/canonical_wav.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_platform_driver.dart';
import 'package:lxbox/vpn/platform_channels.dart';

import 'theme_wav_cases.dart' show makeWav;

class _Clock implements ThemeFeedbackClock {
  int value = 1000000;
  @override
  int get nowMicros => value;
}

class _Capture implements ThemeFeedbackDriver {
  ThemeFeedbackDelivery? delivery;
  @override
  void invalidate(int generation) {}
  @override
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery) async {
    this.delivery = delivery;
    return const ThemeFeedbackDriverResult();
  }
}

Future<ThemeFeedbackDelivery> _accepted(
  _Clock clock, {
  bool sound = true,
}) async {
  final capture = _Capture();
  final dispatcher = ThemeFeedbackDispatcher(driver: capture, clock: clock);
  dispatcher.setSession(
    ThemeFeedbackSession(
      proposal: ThemeFeedback(
        defaults: ThemeFeedbackCue(
          sound: sound
              ? ThemeFeedbackSound.builtIn(
                  ThemeFeedbackEarcon.tick,
                  volumePermille: 350,
                )
              : const ThemeFeedbackSound.off(),
          haptic: const ThemeFeedbackHaptic.preset(
            ThemeFeedbackHapticPreset.selection,
          ),
        ),
      ),
      approved: true,
      activationToken: Object(),
      routeToken: Object(),
      environment: const ThemeFeedbackEnvironment(
        foreground: true,
        routeVisible: true,
        soundSupported: true,
        hapticSupported: true,
        systemSoundEnabled: true,
        systemHapticEnabled: true,
        audibleSoundVolume: true,
        ringer: ThemeFeedbackRinger.normal,
        dndClear: true,
      ),
    ),
  );
  final action = dispatcher.begin(
    ThemeFeedbackAction.commonTap,
    stock: const ThemeFeedbackCue(
      sound: ThemeFeedbackSound.system(),
      haptic: ThemeFeedbackHaptic.off(),
    ),
    accepted: true,
    enabled: true,
  )!;
  await dispatcher.dispatch(action);
  return capture.delivery!;
}

const _caps = <String, Object?>{
  'systemSoundEnabled': true,
  'systemHapticEnabled': true,
  'audibleSoundVolume': true,
  'soundSupported': true,
  'hapticSupported': true,
  'ringer': 'normal',
  'dndClear': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(PlatformChannels.themeFeedback);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'unprepared or expired accepted tap is consumed without native playback',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
      });
      driver.invalidate(delivery.generation);
      expect(
        (await driver.play(delivery)).sound,
        ThemeFeedbackChannelResult.unready,
      );
      expect(await driver.prepare(delivery.generation, const {}), isNotNull);
      expect(
        (await driver.play(delivery)).sound,
        ThemeFeedbackChannelResult.blocked,
      );
      final expired = await _accepted(clock);
      clock.value = expired.expiresAtMicros + 1;
      expect(
        (await driver.play(expired)).haptic,
        ThemeFeedbackChannelResult.blocked,
      );
      expect(methods, isNot(contains('play')));
    },
  );

  test(
    'never-prepared epochs stay local; real prepare and later revoke still invalidate native',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'prepare') {
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        return {'status': 'ready'};
      });
      driver.invalidate(delivery.generation);
      driver.invalidate(delivery.generation + 1);
      // Legacy routes/dispose can advance epochs without touching audio i/o.
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
      expect(
        (await driver.play(delivery)).sound,
        ThemeFeedbackChannelResult.blocked,
      );
      final generation = delivery.generation + 1;
      expect(await driver.prepare(generation, const {}), isNotNull);
      expect(calls.map((c) => c.method), ['invalidate', 'prepare']);
      expect(calls.first.arguments, {'generation': generation});
      driver.invalidate(generation + 1);
      await Future<void>.delayed(Duration.zero);
      expect(calls.map((c) => c.method), [
        'invalidate',
        'prepare',
        'invalidate',
      ]);
      expect(calls.last.arguments, {'generation': generation + 1});
      // The driver remembers that native work was initiated even after revoke.
      driver.invalidate(generation + 2);
      await Future<void>.delayed(Duration.zero);
      expect(calls.last.arguments, {'generation': generation + 2});
      expect(calls.where((c) => c.method == 'invalidate'), hasLength(3));
    },
  );

  test(
    'prepare sends only bounded verified clip bytes and stock, translates a conservative elapsed deadline',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final user = await PortableThemeCodec.decodeSound(makeWav());
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'prepare') {
          final clips = call.arguments['clips'] as Map;
          expect(
            clips.keys,
            unorderedEquals([
              'stock:tick',
              'stock:pop',
              'stock:confirm',
              'stock:soft',
              user.sha256,
            ]),
          );
          for (final bytes in clips.values) {
            expect(
              CanonicalWav.validate(bytes as Uint8List),
              greaterThanOrEqualTo(480),
            );
          }
          expect(
            clips[user.sha256],
            await PortableThemeCodec.verifiedSoundBytes(user),
          );
          // The accepted issue predates handshake receipt by a fractional
          // millisecond. Mapping must floor toward the past, not truncate
          // toward zero and accidentally cross a native focus boundary.
          clock.value += 20500;
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        if (call.method == 'play') {
          return {'sound': 'played', 'haptic': 'played'};
        }
        return {'status': 'ready'};
      });
      final caps = await driver.prepare(delivery.generation, {
        user.sha256: user,
      });
      expect(caps?.ringer, ThemeFeedbackRinger.normal);
      final output = await driver.play(delivery);
      expect(output.sound, ThemeFeedbackChannelResult.played);
      expect(output.haptic, ThemeFeedbackChannelResult.played);
      final args =
          calls.singleWhere((c) => c.method == 'play').arguments as Map;
      expect(
        args.keys,
        unorderedEquals([
          'generation',
          'serial',
          'issuedAtMs',
          'expiresAtMs',
          'sound',
          'haptic',
        ]),
      );
      expect(args['issuedAtMs'], 979);
      expect(
        args['expiresAtMs'],
        1000 + (delivery.expiresAtMicros - 1020500) ~/ 1000,
      );
      expect(args['expiresAtMs'] - args['issuedAtMs'], 180);
      expect(args['sound'], {
        'mode': 'builtIn',
        'earcon': 'tick',
        'volumePermille': 350,
      });
      expect(args['haptic'], {'mode': 'preset', 'preset': 'selection'});
      expect(
        (await driver.play(delivery)).sound,
        ThemeFeedbackChannelResult.blocked,
      );
      expect(calls.where((c) => c.method == 'play'), hasLength(1));
    },
  );

  test('stale prepare response cannot revive an invalidated epoch', () async {
    final clock = _Clock();
    final delivery = await _accepted(clock);
    final driver = ThemeFeedbackPlatformDriver(clock: clock);
    final entered = Completer<void>();
    final response = Completer<Object?>();
    var plays = 0;
    final invalidations = <int>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'invalidate') {
        invalidations.add(call.arguments['generation'] as int);
      }
      if (call.method == 'prepare') {
        entered.complete();
        return response.future;
      }
      if (call.method == 'play') plays++;
      return {'status': 'ready'};
    });
    final pending = driver.prepare(delivery.generation, const {});
    await entered.future;
    driver.invalidate(delivery.generation + 1);
    response.complete({
      'status': 'ready',
      'elapsedMs': 1000,
      'capabilities': _caps,
    });
    expect(await pending, isNull);
    expect(
      (await driver.play(delivery)).sound,
      ThemeFeedbackChannelResult.blocked,
    );
    expect(plays, 0);
    expect(invalidations, [delivery.generation, delivery.generation + 1]);
  });

  test(
    'forged clip never reaches native preload and stale playback response is suppressed',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final clip = await PortableThemeCodec.decodeSound(makeWav());
      final forged = ThemeFeedbackClip(
        mimeType: clip.mimeType,
        bytes: clip.bytes,
        data: clip.data,
        sampleCount: clip.sampleCount,
        sha256: 'a' * 64,
      );
      final entered = Completer<void>();
      final late = Completer<Object?>();
      var prepares = 0;
      var plays = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') {
          prepares++;
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        if (call.method == 'play') {
          plays++;
          entered.complete();
          return late.future;
        }
        return {'status': 'ready'};
      });
      expect(
        await driver.prepare(delivery.generation, {forged.sha256: forged}),
        isNull,
      );
      expect(prepares, 0);
      await driver.prepare(delivery.generation, const {});
      final pending = driver.play(delivery);
      await entered.future;
      driver.invalidate(delivery.generation + 1);
      late.complete({'sound': 'played', 'haptic': 'played'});
      expect((await pending).sound, ThemeFeedbackChannelResult.blocked);
      expect(plays, 1);
    },
  );

  test(
    'unanswered native call releases the delivery by its deadline without replay',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final pendingNative = Completer<Object?>();
      var plays = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') {
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        if (call.method == 'play') {
          plays++;
          return pendingNative.future;
        }
        return {'status': 'ready'};
      });
      await driver.prepare(delivery.generation, const {});
      try {
        // A detached or wedged plugin must not hold the dispatcher's per-axis
        // in-flight state forever. No platform fallback or retry is allowed.
        final result = await driver
            .play(delivery)
            .timeout(const Duration(milliseconds: 700));
        expect(result.sound, ThemeFeedbackChannelResult.unready);
        expect(result.haptic, ThemeFeedbackChannelResult.unready);
      } finally {
        pendingNative.complete({'sound': 'played', 'haptic': 'played'});
      }
      expect(
        (await driver.play(delivery)).sound,
        ThemeFeedbackChannelResult.blocked,
      );
      expect(plays, 1);
    },
  );

  test(
    'sound master off uses an empty native bank yet keeps haptic playback available',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock, sound: false);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      final clip = await PortableThemeCodec.decodeSound(makeWav());
      var preparations = 0;
      var plays = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') {
          preparations++;
          expect(call.arguments['clips'], isEmpty);
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        if (call.method == 'play') {
          plays++;
          final args = call.arguments as Map;
          expect(args.containsKey('sound'), isFalse);
          expect(args['haptic'], {'mode': 'preset', 'preset': 'selection'});
          return {'sound': 'notRequested', 'haptic': 'played'};
        }
        return {'status': 'ready'};
      });
      final caps = await driver.prepare(delivery.generation, {
        clip.sha256: clip,
      }, preloadSounds: false);
      expect(caps, isNotNull);
      final result = await driver.play(delivery);
      expect(result.sound, ThemeFeedbackChannelResult.notRequested);
      expect(result.haptic, ThemeFeedbackChannelResult.played);
      expect(preparations, 1);
      expect(plays, 1);
    },
  );

  test(
    'malformed native output never invents success or a missing axis; unknown system snapshot conservative',
    () async {
      final clock = _Clock();
      final delivery = await _accepted(clock, sound: false);
      final driver = ThemeFeedbackPlatformDriver(clock: clock);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') {
          return {'status': 'ready', 'elapsedMs': 1000, 'capabilities': _caps};
        }
        if (call.method == 'capabilities') {
          return {'ringer': 'unknown', 'systemSoundEnabled': 'yes'};
        }
        if (call.method == 'play') {
          return {'sound': 'played', 'haptic': 'private unsupported state'};
        }
        return {'status': 'ready'};
      });
      await driver.prepare(delivery.generation, const {});
      final output = await driver.play(delivery);
      expect(output.sound, ThemeFeedbackChannelResult.notRequested);
      expect(output.haptic, ThemeFeedbackChannelResult.failed);
      final caps = await driver.refreshCapabilities();
      expect(caps.ringer, ThemeFeedbackRinger.unknown);
      expect(caps.systemSoundEnabled, isNull);
    },
  );
}
