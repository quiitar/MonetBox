import 'dart:async';
import 'dart:io';

import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

final tick = ThemeFeedbackSound.builtIn(
  ThemeFeedbackEarcon.tick,
  volumePermille: 350,
);
final pulse = ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.selection);
const noSound = ThemeFeedbackSound.off();
const noHaptic = ThemeFeedbackHaptic.off();
const stockMaterial = ThemeFeedbackCue(
  sound: ThemeFeedbackSound.system(),
  haptic: noHaptic,
);
const stockSilent = ThemeFeedbackCue(sound: noSound, haptic: noHaptic);

ThemeFeedback feedback(ThemeFeedbackCue defaults) =>
    ThemeFeedback(defaults: defaults);

ThemeFeedbackEnvironment environment({
  bool foreground = true,
  bool routeVisible = true,
  bool soundMasterEnabled = true,
  bool hapticMasterEnabled = true,
  bool? systemSoundEnabled = true,
  bool? systemHapticEnabled = true,
  bool? audibleSoundVolume = true,
  bool? soundSupported = true,
  bool? hapticSupported = true,
  ThemeFeedbackRinger ringer = ThemeFeedbackRinger.normal,
  bool? dndClear = true,
}) => ThemeFeedbackEnvironment(
  foreground: foreground,
  routeVisible: routeVisible,
  soundMasterEnabled: soundMasterEnabled,
  hapticMasterEnabled: hapticMasterEnabled,
  systemSoundEnabled: systemSoundEnabled,
  systemHapticEnabled: systemHapticEnabled,
  audibleSoundVolume: audibleSoundVolume,
  soundSupported: soundSupported,
  hapticSupported: hapticSupported,
  ringer: ringer,
  dndClear: dndClear,
);

class FakeClock implements ThemeFeedbackClock {
  int value = 0;
  @override
  int get nowMicros => value;
  void advance(int millis) => value += millis * 1000;
}

class FakeDriver implements ThemeFeedbackDriver {
  final calls = <ThemeFeedbackDelivery>[];
  final invalidations = <int>[];
  Future<ThemeFeedbackDriverResult> Function(ThemeFeedbackDelivery)? playHook;

  @override
  void invalidate(int generation) => invalidations.add(generation);

  @override
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery) {
    calls.add(delivery);
    return playHook?.call(delivery) ??
        Future.value(
          ThemeFeedbackDriverResult(
            sound: delivery.sound == null
                ? ThemeFeedbackChannelResult.notRequested
                : ThemeFeedbackChannelResult.played,
            haptic: delivery.haptic == null
                ? ThemeFeedbackChannelResult.notRequested
                : ThemeFeedbackChannelResult.played,
          ),
        );
  }
}

class Harness {
  final clock = FakeClock();
  final driver = FakeDriver();
  late final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock);
  final route = Object();
  final activation = Object();
  final draft = Object();

  void configure(
    ThemeFeedback? proposal, {
    bool approved = true,
    Object? activationOverride,
    Object? routeOverride,
    Object? draftOverride,
    ThemeFeedbackEnvironment? policy,
    bool hasActivation = true,
    bool hasRoute = true,
  }) {
    dispatcher.setSession(
      ThemeFeedbackSession(
        proposal: proposal,
        approved: approved,
        activationToken: hasActivation
            ? activationOverride ?? activation
            : null,
        routeToken: hasRoute ? routeOverride ?? route : null,
        previewToken: draftOverride ?? draft,
        environment: policy ?? environment(),
      ),
    );
  }

  ThemeFeedbackActivation? begin(
    ThemeFeedbackAction action, {
    ThemeFeedbackCue stock = stockMaterial,
    bool accepted = true,
    bool enabled = true,
  }) => dispatcher.begin(
    action,
    stock: stock,
    accepted: accepted,
    enabled: enabled,
  );

  Future<ThemeFeedbackDispatchResult> tap(
    ThemeFeedbackAction action, {
    ThemeFeedbackCue stock = stockMaterial,
  }) => dispatcher.dispatch(begin(action, stock: stock)!);
}

const tapAction = ThemeFeedbackAction.commonTap;

final feedbackDispatcherCases = <String, Future<void> Function()>{
  'no grant or active token never overrides stock feedback': () async {
    final h = Harness();
    final proposal = feedback(ThemeFeedbackCue(sound: tick, haptic: pulse));
    for (final (profile, approved, hasActivation) in [
      (null, false, false),
      (proposal, false, true),
      (proposal, true, false),
    ]) {
      h.configure(profile, approved: approved, hasActivation: hasActivation);
      check(
        !h.dispatcher.ownsAction(tapAction, stock: stockMaterial),
        'stock owner unchanged',
      );
      final result = await h.tap(tapAction);
      check(
        result.status == ThemeFeedbackDispatchStatus.legacy,
        'legacy result',
      );
      check(h.driver.calls.isEmpty, 'no fabricated cue');
    }
    h.configure(ThemeFeedback());
    check(
      !h.dispatcher.ownsAction(tapAction, stock: stockMaterial),
      'empty approved profile is exact stock',
    );
  },

  'sound only vibration only both and silence remain independent': () async {
    for (final (sound, haptic) in [
      (tick, noHaptic),
      (noSound, pulse),
      (tick, pulse),
      (noSound, noHaptic),
    ]) {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: sound, haptic: haptic)));
      final result = await h.tap(tapAction);
      final wantSound = sound != noSound;
      final wantHaptic = haptic != noHaptic;
      check(
        result.output.sound ==
            (wantSound
                ? ThemeFeedbackChannelResult.played
                : ThemeFeedbackChannelResult.notRequested),
        'sound axis',
      );
      check(
        result.output.haptic ==
            (wantHaptic
                ? ThemeFeedbackChannelResult.played
                : ThemeFeedbackChannelResult.notRequested),
        'haptic axis',
      );
      check(
        h.driver.calls.length == (wantSound || wantHaptic ? 1 : 0),
        'one request',
      );
      if (h.driver.calls.isNotEmpty) {
        final call = h.driver.calls.single;
        check(call.sound == (wantSound ? sound : null), 'typed sound');
        check(call.haptic == (wantHaptic ? haptic : null), 'typed haptic');
      }
    }
  },

  'action group profile and stock inheritance resolve each axis': () async {
    final h = Harness();
    h.configure(
      ThemeFeedback(
        defaults: ThemeFeedbackCue(sound: tick),
        groups: {ThemeFeedbackGroup.home: ThemeFeedbackCue(haptic: pulse)},
        actions: {
          ThemeFeedbackAction.homeConnect: const ThemeFeedbackCue(
            sound: noSound,
          ),
        },
      ),
    );
    final connect = await h.tap(ThemeFeedbackAction.homeConnect);
    check(
      connect.output.haptic == ThemeFeedbackChannelResult.played,
      'group vibration',
    );
    check(h.driver.calls.single.sound == null, 'action off beats default');
    h.clock.advance(110);
    await h.tap(ThemeFeedbackAction.homeDisconnect);
    check(
      h.driver.calls.last.sound == tick && h.driver.calls.last.haptic == pulse,
      'profile + group',
    );
    h.clock.advance(110);
    await h.tap(ThemeFeedbackAction.navHome);
    check(
      h.driver.calls.last.sound == tick && h.driver.calls.last.haptic == null,
      'stock haptic off',
    );
  },

  'master mute suppresses legacy owners and gate channels independently':
      () async {
        final h = Harness();
        h.configure(
          null,
          approved: false,
          policy: environment(soundMasterEnabled: false),
        );
        check(
          h.dispatcher.ownsAction(tapAction, stock: stockMaterial),
          'mute owns stock',
        );
        final mute = await h.tap(tapAction);
        check(
          mute.output.sound == ThemeFeedbackChannelResult.blocked,
          'host master gate',
        );
        check(h.driver.calls.isEmpty, 'no old click from dispatcher');
        h.configure(
          feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
          policy: environment(soundMasterEnabled: false),
        );
        final hapticOnly = await h.tap(tapAction);
        check(
          hapticOnly.output.haptic == ThemeFeedbackChannelResult.played,
          'haptic independently allowed',
        );
        check(h.driver.calls.last.sound == null, 'muted audio omitted');
        h.clock.advance(110);
        h.configure(
          feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
          policy: environment(hapticMasterEnabled: false),
        );
        final soundOnly = await h.tap(tapAction);
        check(
          soundOnly.output.sound == ThemeFeedbackChannelResult.played,
          'sound independently allowed',
        );
        check(h.driver.calls.last.haptic == null, 'muted motor omitted');
      },

  'ringer DND volume touch and hardware masks fail conservatively': () async {
    for (final (policy, sound, haptic) in [
      (environment(), true, true),
      (environment(ringer: ThemeFeedbackRinger.vibrate), false, true),
      (environment(ringer: ThemeFeedbackRinger.silent), false, false),
      (environment(ringer: ThemeFeedbackRinger.unknown), false, false),
      (environment(dndClear: null), false, false),
      (environment(dndClear: false), false, false),
      (environment(audibleSoundVolume: false), false, true),
      (environment(systemSoundEnabled: null), false, true),
      (environment(systemHapticEnabled: false), true, false),
      (environment(soundSupported: false, hapticSupported: null), false, false),
    ]) {
      final h = Harness();
      h.configure(
        feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
        policy: policy,
      );
      final result = await h.tap(tapAction);
      check(
        (result.output.sound == ThemeFeedbackChannelResult.played) == sound,
        'sound safety',
      );
      check(
        (result.output.haptic == ThemeFeedbackChannelResult.played) == haptic,
        'haptic safety',
      );
      check(
        h.driver.calls.length == (sound || haptic ? 1 : 0),
        'no output when denied',
      );
    }
  },

  'disabled rejected hidden or foreign accepted tokens never emit': () async {
    final h = Harness();
    final proposal = feedback(ThemeFeedbackCue(sound: tick, haptic: pulse));
    h.configure(proposal);
    check(h.begin(tapAction, enabled: false) == null, 'disabled');
    check(h.begin(tapAction, accepted: false) == null, 'rejected');
    check(
      h.begin(ThemeFeedbackAction.homeConnected) == null,
      'terminal not a tap',
    );
    final other = Harness()..configure(proposal);
    final token = h.begin(tapAction)!;
    final result = await other.dispatcher.dispatch(token);
    check(
      result.status == ThemeFeedbackDispatchStatus.rejected,
      'foreign owner',
    );
    check(other.driver.calls.isEmpty, 'foreign no output');
    final first = await h.dispatcher.dispatch(token);
    check(
      first.output.sound == ThemeFeedbackChannelResult.played,
      'true owner still accepts',
    );
    await h.dispatcher.dispatch(token);
    check(h.driver.calls.length == 1, 'one-use token');
    h.configure(proposal, policy: environment(foreground: false));
    check(h.begin(tapAction) == null, 'background input ignored');
    h.configure(proposal, policy: environment(routeVisible: false));
    check(h.begin(tapAction) == null, 'hidden route ignored');
    h.configure(proposal, hasRoute: false);
    check(h.begin(tapAction) == null, 'missing route identity ignored');
  },

  'expiry and revision changes invalidate tickets without replay': () async {
    final h = Harness();
    final proposal = feedback(ThemeFeedbackCue(sound: tick, haptic: pulse));
    h.configure(proposal);
    final expired = h.begin(tapAction)!;
    h.clock.advance(181);
    check(
      (await h.dispatcher.dispatch(expired)).status ==
          ThemeFeedbackDispatchStatus.stale,
      'expired',
    );
    final old = h.begin(tapAction)!;
    final oldGeneration = h.dispatcher.generation;
    h.configure(proposal, activationOverride: Object());
    check(h.dispatcher.generation > oldGeneration, 'generation changes');
    check(
      (await h.dispatcher.dispatch(old)).status ==
          ThemeFeedbackDispatchStatus.stale,
      'old selection',
    );
    check(h.driver.calls.isEmpty, 'no stale sound');
    check(
      h.driver.invalidations.last == h.dispatcher.generation,
      'driver invalidated',
    );
  },

  'rapid accepted actions are dropped per axis rather than enqueued': () async {
    final h = Harness();
    h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
    await h.tap(tapAction);
    h.clock.advance(40);
    final busy = await h.tap(ThemeFeedbackAction.commonMenu);
    check(
      busy.output.sound == ThemeFeedbackChannelResult.busy,
      'global cross-action sound limit',
    );
    check(
      busy.output.haptic == ThemeFeedbackChannelResult.busy,
      'global cross-action haptic limit',
    );
    h.clock.advance(70);
    check(h.driver.calls.length == 1, 'throttled event never queued');
    await h.tap(ThemeFeedbackAction.commonMenu);
    check(h.driver.calls.length == 2, 'new accepted input after limit');
  },

  'inflight sound cannot block a separately allowed tactile action': () async {
    final h = Harness();
    final pending = Completer<ThemeFeedbackDriverResult>();
    h.driver.playHook = (call) => h.driver.calls.length == 1
        ? pending.future
        : Future.value(
            const ThemeFeedbackDriverResult(
              haptic: ThemeFeedbackChannelResult.played,
            ),
          );
    h.configure(
      ThemeFeedback(
        defaults: ThemeFeedbackCue(sound: tick, haptic: pulse),
        actions: {tapAction: const ThemeFeedbackCue(haptic: noHaptic)},
      ),
    );
    final first = h.tap(tapAction);
    check(h.driver.calls.length == 1, 'invoked immediately');
    h.clock.advance(110);
    final next = await h.tap(ThemeFeedbackAction.commonMenu);
    check(
      next.output.sound == ThemeFeedbackChannelResult.busy,
      'inflight sound dropped',
    );
    check(
      next.output.haptic == ThemeFeedbackChannelResult.played,
      'independent motor',
    );
    check(
      h.driver.calls.last.sound == null && h.driver.calls.last.haptic == pulse,
      'one typed request',
    );
    pending.complete(
      const ThemeFeedbackDriverResult(sound: ThemeFeedbackChannelResult.played),
    );
    await first;
    check(h.driver.calls.length == 2, 'no replay on completion');
  },

  'old async driver acknowledgement does not revive a new scene': () async {
    final h = Harness();
    final pending = Completer<ThemeFeedbackDriverResult>();
    h.driver.playHook = (_) => pending.future;
    final proposal = feedback(ThemeFeedbackCue(sound: tick, haptic: pulse));
    h.configure(proposal);
    final future = h.tap(tapAction);
    h.configure(proposal, routeOverride: Object());
    h.clock.advance(300);
    pending.complete(
      const ThemeFeedbackDriverResult(
        sound: ThemeFeedbackChannelResult.played,
        haptic: ThemeFeedbackChannelResult.played,
      ),
    );
    final result = await future;
    check(
      result.status == ThemeFeedbackDispatchStatus.stale,
      'old result ignored',
    );
    check(h.driver.calls.length == 1, 'no replay');
    check(h.driver.invalidations.last == h.dispatcher.generation, 'stop scope');
  },

  'explicit draft audition does not require or grant theme activation':
      () async {
        final h = Harness();
        h.configure(
          feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
          approved: false,
        );
        check(h.driver.calls.isEmpty, 'configure never auditions');
        final invalid = await h.dispatcher.audition(
          previewToken: Object(),
          cue: ThemeFeedbackCue(sound: tick),
        );
        check(invalid.status == ThemeFeedbackDispatchStatus.stale, 'old draft');
        final preview = await h.dispatcher.audition(
          previewToken: h.draft,
          cue: ThemeFeedbackCue(sound: tick),
        );
        check(
          preview.output.sound == ThemeFeedbackChannelResult.played,
          'deliberate play',
        );
        final call = h.driver.calls.single;
        check(
          call.action == null &&
              call.origin == ThemeFeedbackOrigin.preview &&
              call.haptic == null,
          'isolated explicit axis',
        );
        check(
          !h.dispatcher.ownsAction(tapAction, stock: stockMaterial),
          'does not enable profile',
        );
        h.configure(null, approved: false, draftOverride: Object());
        check(
          h.driver.invalidations.last == h.dispatcher.generation,
          'changing draft invalidates playback',
        );
      },

  'draft preparation cannot extend the original user audition deadline':
      () async {
        final h = Harness();
        h.configure(null, approved: false);
        final deadline =
            h.clock.nowMicros +
            ThemeFeedbackDispatcher.activationBudget.inMicroseconds;
        h.clock.advance(181);
        final expired = await h.dispatcher.audition(
          previewToken: h.draft,
          cue: ThemeFeedbackCue(sound: tick),
          deadlineMicros: deadline,
        );
        check(
          expired.status == ThemeFeedbackDispatchStatus.stale,
          'expired original request',
        );
        check(h.driver.calls.isEmpty, 'never play late prepared clip');
        final remaining = h.clock.nowMicros + 30 * 1000;
        await h.dispatcher.audition(
          previewToken: h.draft,
          cue: ThemeFeedbackCue(sound: tick),
          deadlineMicros: remaining,
        );
        check(
          h.driver.calls.single.expiresAtMicros == remaining,
          'native budget is remaining original intent, not another 180ms',
        );
      },

  'preview obeys master and system gates with no stock fallback': () async {
    final h = Harness();
    h.configure(
      null,
      approved: false,
      policy: environment(soundMasterEnabled: false, dndClear: null),
    );
    final result = await h.dispatcher.audition(
      previewToken: h.draft,
      cue: ThemeFeedbackCue(sound: tick, haptic: pulse),
    );
    check(
      result.output.sound == ThemeFeedbackChannelResult.blocked &&
          result.output.haptic == ThemeFeedbackChannelResult.blocked,
      'preview gates',
    );
    check(h.driver.calls.isEmpty, 'no fallback');
  },

  'only a matched single truthful user completion may emit a terminal effect':
      () async {
        final h = Harness();
        h.configure(
          ThemeFeedback(
            actions: {
              ThemeFeedbackAction.homeConnected: ThemeFeedbackCue(sound: tick),
            },
          ),
        );
        final start = h.begin(
          ThemeFeedbackAction.homeConnect,
          stock: stockSilent,
        )!;
        await h.dispatcher.dispatch(start);
        check(h.driver.calls.isEmpty, 'tap inherits stock');
        final wrong = await h.dispatcher.complete(
          start,
          ThemeFeedbackAction.homeDisconnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(
          wrong.status == ThemeFeedbackDispatchStatus.rejected,
          'unrelated outcome',
        );
        final unverified = await h.dispatcher.complete(
          start,
          ThemeFeedbackAction.homeConnected,
          stock: stockSilent,
          verifiedUserOutcome: false,
        );
        check(
          unverified.status == ThemeFeedbackDispatchStatus.rejected,
          'not confirmed',
        );
        final valid = await h.dispatcher.complete(
          start,
          ThemeFeedbackAction.homeConnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(
          valid.output.sound == ThemeFeedbackChannelResult.played,
          'confirmed user outcome',
        );
        check(
          h.driver.calls.single.origin == ThemeFeedbackOrigin.completion,
          'separate origin',
        );
        await h.dispatcher.complete(
          start,
          ThemeFeedbackAction.homeConnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(h.driver.calls.length == 1, 'one completion');
      },

  'a legacy owner may preserve stock itself and retain a true user receipt':
      () async {
        final h = Harness();
        h.configure(
          ThemeFeedback(
            actions: {
              ThemeFeedbackAction.homeConnected: ThemeFeedbackCue(sound: tick),
            },
          ),
        );
        check(
          !h.dispatcher.hasCustomOverride(
            ThemeFeedbackAction.homeConnect,
            stock: stockMaterial,
          ),
          'tap really inherits stock',
        );
        final receipt = h.dispatcher.acceptLegacy(
          ThemeFeedbackAction.homeConnect,
          stock: stockMaterial,
        )!;
        check(
          h.driver.calls.isEmpty,
          'legacy owner plays stock itself, never a second driver cue',
        );
        final result = await h.dispatcher.complete(
          receipt,
          ThemeFeedbackAction.homeConnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(
          result.output.sound == ThemeFeedbackChannelResult.played,
          'truthful future user outcome still has a causal token',
        );
        check(h.driver.calls.length == 1, 'only configured completion emitted');
      },

  'terminal outcome cannot cross profile activation rejection or expiry':
      () async {
        final h = Harness();
        final proposal = ThemeFeedback(
          actions: {
            ThemeFeedbackAction.homeDisconnected: ThemeFeedbackCue(sound: tick),
          },
        );
        h.configure(proposal);
        final ticket = h.begin(
          ThemeFeedbackAction.homeDisconnect,
          stock: stockSilent,
        )!;
        await h.dispatcher.dispatch(ticket);
        h.configure(proposal, activationOverride: Object());
        final stale = await h.dispatcher.complete(
          ticket,
          ThemeFeedbackAction.homeDisconnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(
          stale.status == ThemeFeedbackDispatchStatus.stale,
          'changed authorization',
        );
        final later = h.begin(
          ThemeFeedbackAction.homeDisconnect,
          stock: stockSilent,
        )!;
        await h.dispatcher.dispatch(later);
        h.clock.advance(31 * 1000);
        final expired = await h.dispatcher.complete(
          later,
          ThemeFeedbackAction.homeDisconnected,
          stock: stockSilent,
          verifiedUserOutcome: true,
        );
        check(
          expired.status == ThemeFeedbackDispatchStatus.stale,
          'completion deadline',
        );
        check(h.driver.calls.isEmpty, 'no late terminal output');
      },

  'driver failure and unsupported output never causes a legacy replay':
      () async {
        final h = Harness();
        h.driver.playHook = (_) => throw StateError('driver error');
        h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
        final result = await h.tap(tapAction);
        check(
          result.output.sound == ThemeFeedbackChannelResult.failed &&
              result.output.haptic == ThemeFeedbackChannelResult.failed,
          'failure isolated',
        );
        check(h.driver.calls.length == 1, 'one failing request');
        h.clock.advance(110);
        h.driver.playHook = (_) async => const ThemeFeedbackDriverResult(
          sound: ThemeFeedbackChannelResult.unsupported,
          haptic: ThemeFeedbackChannelResult.played,
        );
        final next = await h.tap(tapAction);
        check(
          next.output.sound == ThemeFeedbackChannelResult.unsupported &&
              next.output.haptic == ThemeFeedbackChannelResult.played,
          'no unexpected default sound',
        );
        check(h.driver.calls.length == 2, 'one request each');
      },

  'zero volume is a silent axis and dispose refuses all further tokens':
      () async {
        final h = Harness();
        h.configure(
          feedback(
            ThemeFeedbackCue(
              sound: ThemeFeedbackSound.builtIn(
                ThemeFeedbackEarcon.tick,
                volumePermille: 0,
              ),
              haptic: noHaptic,
            ),
          ),
        );
        final result = await h.tap(tapAction);
        check(
          result.output.sound == ThemeFeedbackChannelResult.notRequested,
          'volume 0',
        );
        check(h.driver.calls.isEmpty, 'no muted driver call');
        h.dispatcher.dispose();
        check(h.begin(tapAction) == null, 'disposed input');
        check(
          h.driver.invalidations.last == h.dispatcher.generation,
          'disposed native generation',
        );
      },
};

Future<void> main() async {
  var count = 0;
  for (final entry in feedbackDispatcherCases.entries) {
    await entry.value();
    stdout.writeln('PASS ${entry.key}');
    count++;
  }
  stdout.writeln('$count/$count feedback dispatcher cases passed');
}
