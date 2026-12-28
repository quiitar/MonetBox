import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:lxbox/models/theme_profile.dart';

import 'theme_personalization_cases.dart' show v2Fixture;
import 'theme_profile_cases.dart' show fixture, check, rejects;

Map<String, Object?> clipFixture({String sha = 'a', int samples = 480}) {
  final bytes = 44 + samples * 2;
  return {
    'mimeType': 'audio/wav',
    'bytes': bytes,
    'sha256': sha * 64,
    'sampleCount': samples,
    // Structural descriptor only. Intentionally not a verified RIFF or digest;
    // untrusted import has to use the independent strict audio codec.
    'data': base64Encode(Uint8List(bytes)),
  };
}

Map<String, Object?> emptyFeedback() => {
  'defaults': <String, Object?>{},
  'groups': <String, Object?>{},
  'actions': <String, Object?>{},
  'clips': <String, Object?>{},
};

Map<String, Object?> v3Fixture([Map<String, Object?>? feedback]) => {
  ...v2Fixture(),
  'schemaVersion': 3,
  'feedback': feedback ?? emptyFeedback(),
};

final feedbackCases = <String, void Function()>{
  'empty v3 is explicit and exact; v1/v2 remain exact': () {
    for (final raw in [fixture(), v2Fixture(), v3Fixture()]) {
      final profile = ThemeProfile.fromJson(raw);
      check(
        jsonEncode(profile.toJson()) == jsonEncode(raw),
        'exact roundtrip for v${raw['schemaVersion']}',
      );
      check(ThemeProfile.fromJson(profile.toJson()) == profile, 'equality');
      check(
        ThemeProfile.fromJson(profile.toJson()).hashCode == profile.hashCode,
        'hash equality',
      );
    }
    check(ThemeProfile.maxManifestBytes == 1600000, 'old envelope cap');
    for (final raw in [fixture(), v2Fixture()]) {
      rejects(
        () => ThemeProfile.fromJson({...raw, 'feedback': emptyFeedback()}),
        'older schema rejects feedback',
      );
    }
    for (final absent in ['personalization', 'feedback']) {
      rejects(
        () => ThemeProfile.fromJson(v3Fixture()..remove(absent)),
        'v3 must contain $absent',
      );
    }
    rejects(
      () => ThemeProfile.fromJson({...v3Fixture(), 'schemaVersion': 4}),
      'unknown future version',
    );
  },
  'nested overrides resolve each axis independently with explicit off': () {
    final feedback = ThemeFeedback.fromJson({
      ...emptyFeedback(),
      'defaults': {
        'sound': {'mode': 'builtIn', 'earcon': 'tick', 'volumePermille': 350},
        'haptic': {'mode': 'system'},
      },
      'groups': {
        'home': {
          'haptic': {'mode': 'preset', 'preset': 'lightImpact'},
        },
      },
      'actions': {
        'home.connect': {
          'sound': {'mode': 'off'},
        },
        'home.disconnect': {
          'haptic': {'mode': 'off'},
        },
      },
    });
    final stock = ThemeFeedbackCue(
      sound: const ThemeFeedbackSound.off(),
      haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.selection),
    );
    final connect = feedback.resolve(
      ThemeFeedbackAction.homeConnect,
      stock: stock,
    );
    check(
      connect.sound == const ThemeFeedbackSound.off(),
      'sound off suppresses',
    );
    check(
      connect.haptic ==
          ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.lightImpact),
      'category haptic',
    );
    final disconnect = feedback.resolve(
      ThemeFeedbackAction.homeDisconnect,
      stock: stock,
    );
    check(
      disconnect.sound ==
          ThemeFeedbackSound.builtIn(
            ThemeFeedbackEarcon.tick,
            volumePermille: 350,
          ),
      'master sound',
    );
    check(
      disconnect.haptic == const ThemeFeedbackHaptic.off(),
      'haptic off suppresses',
    );
    final nav = feedback.resolve(ThemeFeedbackAction.navHome, stock: stock);
    check(nav.haptic == const ThemeFeedbackHaptic.system(), 'master haptic');
    final reset = feedback
        .withAction(ThemeFeedbackAction.homeConnect, null)
        .withGroup(ThemeFeedbackGroup.home, const ThemeFeedbackCue())
        .withDefaults(const ThemeFeedbackCue());
    check(
      reset.resolve(ThemeFeedbackAction.homeConnect, stock: stock) == stock,
      'stock inherited',
    );
    final reverse = ThemeFeedback(
      actions: {
        ThemeFeedbackAction.homeDisconnect: const ThemeFeedbackCue(
          haptic: ThemeFeedbackHaptic.off(),
        ),
        ThemeFeedbackAction.homeConnect: const ThemeFeedbackCue(
          sound: ThemeFeedbackSound.off(),
        ),
      },
      groups: feedback.groups,
      defaults: feedback.defaults,
    );
    check(
      reverse == feedback && reverse.hashCode == feedback.hashCode,
      'map equality order-independent',
    );
    check(
      feedback.actions.containsKey(ThemeFeedbackAction.homeConnect),
      'immutable edits',
    );
    rejects(
      () => reset.resolve(
        ThemeFeedbackAction.homeConnect,
        stock: const ThemeFeedbackCue(),
      ),
      'stock must be complete',
    );
  },
  'stable action registry includes generic fallback and distinct terminal events':
      () {
        final actions = ThemeFeedbackAction.values;
        check(
          actions.map((a) => a.wireName).toSet().length == actions.length,
          'unique stable wire',
        );
        for (final action in actions) {
          check(
            ThemeFeedbackAction.fromWire(action.wireName) == action,
            'wire name roundtrip',
          );
        }
        for (final group in ThemeFeedbackGroup.values) {
          final fallback = group.genericAction;
          check(
            fallback.group == group && fallback.wireName.endsWith('.generic'),
            'category fallback',
          );
          check(
            actions.where((a) => a.group == group).length >= 4,
            'useful category coverage',
          );
        }
        check(
          ThemeFeedbackAction.homeConnect.wireName == 'home.connect',
          'connect stable ID',
        );
        check(
          ThemeFeedbackAction.homeConnected.wireName == 'home.connected',
          'confirmed connect stable ID',
        );
        check(
          ThemeFeedbackAction.homeDisconnect.wireName == 'home.disconnect',
          'disconnect stable ID',
        );
        check(
          ThemeFeedbackAction.homeDisconnected.wireName == 'home.disconnected',
          'confirmed disconnect stable ID',
        );
        check(
          ThemeFeedbackAction.homeConnected.requiresUserInitiatedCompletion &&
              ThemeFeedbackAction
                  .homeDisconnected
                  .requiresUserInitiatedCompletion,
          'terminal flags',
        );
        check(
          !ThemeFeedbackAction.homeConnect.requiresUserInitiatedCompletion,
          'ordinary tap',
        );
        for (final (action, wire) in [
          (ThemeFeedbackAction.navHome, 'nav.home'),
          (ThemeFeedbackAction.navServers, 'nav.servers'),
          (ThemeFeedbackAction.navSettings, 'nav.settings'),
          (ThemeFeedbackAction.navRoutes, 'nav.routes'),
          (ThemeFeedbackAction.homeCancel, 'home.cancel'),
          (ThemeFeedbackAction.homeStop, 'home.stop'),
          (ThemeFeedbackAction.sourceRefreshOne, 'source.refreshOne'),
          (ThemeFeedbackAction.sourceRefreshAll, 'source.refreshAll'),
          (ThemeFeedbackAction.nodeSelect, 'node.select'),
          (ThemeFeedbackAction.nodeDetail, 'node.detail'),
          (ThemeFeedbackAction.settingsAppearance, 'settings.appearance'),
          (ThemeFeedbackAction.settingsDevice, 'settings.device'),
          (ThemeFeedbackAction.settingsStudio, 'settings.studio'),
          (ThemeFeedbackAction.commonSwitch, 'common.switch'),
          (ThemeFeedbackAction.commonRadio, 'common.radio'),
          (ThemeFeedbackAction.commonMenu, 'common.menu'),
          (ThemeFeedbackAction.commonExpand, 'common.expand'),
          (ThemeFeedbackAction.commonSlider, 'common.slider'),
          (ThemeFeedbackAction.commonBack, 'common.back'),
        ]) {
          check(action.wireName == wire, 'stable wire $wire');
        }
        check(
          ThemeFeedbackAction.homeConnect.stock ==
              ThemeFeedbackStock.mediumImpact,
          'known hero baseline',
        );
        check(
          ThemeFeedbackAction.homeConnected.stock ==
              ThemeFeedbackStock.lightImpact,
          'known completion baseline',
        );
        check(
          ThemeFeedbackAction.navHome.stock == ThemeFeedbackStock.selection,
          'known nav baseline',
        );
        for (final unsafe in [
          'unsupported.action',
          'home.crashed',
          'consent.accept',
          'studio.playSound',
        ]) {
          rejects(
            () => ThemeFeedbackAction.fromWire(unsafe),
            'unsupported action',
          );
        }
      },
  'sound and haptic are strictly typed independent modes': () {
    final hash = 'a' * 64;
    final sounds = [
      const ThemeFeedbackSound.off(),
      const ThemeFeedbackSound.system(),
      ThemeFeedbackSound.builtIn(ThemeFeedbackEarcon.tick, volumePermille: 0),
      ThemeFeedbackSound.builtIn(
        ThemeFeedbackEarcon.confirm,
        volumePermille: 1000,
      ),
      ThemeFeedbackSound.clip(hash, volumePermille: 450),
    ];
    final source = [
      ThemeFeedbackPulse(
        durationMs: 65,
        gapAfterMs: 20,
        amplitudePermille: 800,
      ),
      ThemeFeedbackPulse(durationMs: 70, gapAfterMs: 0, amplitudePermille: 400),
    ];
    final custom = ThemeFeedbackHaptic.pattern(source);
    source.clear();
    check(custom.pulses.length == 2, 'pattern copies list');
    final haptics = [
      const ThemeFeedbackHaptic.off(),
      const ThemeFeedbackHaptic.system(),
      ...ThemeFeedbackHapticPreset.values.map(ThemeFeedbackHaptic.preset),
      custom,
    ];
    for (final sound in sounds) {
      check(
        ThemeFeedbackSound.fromJson(sound.toJson()) == sound,
        'sound roundtrip ${sound.mode}',
      );
      for (final haptic in haptics) {
        final cue = ThemeFeedbackCue(sound: sound, haptic: haptic);
        check(
          ThemeFeedbackCue.fromJson(cue.toJson()) == cue,
          'cue combination',
        );
        check(
          ThemeFeedbackCue.fromJson(cue.toJson()).hashCode == cue.hashCode,
          'cue hash',
        );
      }
    }
    check(
      custom.pulses.first.durationMs == 65 &&
          custom.pulses.last.gapAfterMs == 0,
      'exact pulses',
    );
    check(
      custom == ThemeFeedbackHaptic.fromJson(custom.toJson()),
      'pattern equality',
    );
    check(
      custom.hashCode == ThemeFeedbackHaptic.fromJson(custom.toJson()).hashCode,
      'pattern hash',
    );
    try {
      custom.pulses.clear();
      throw StateError('mutable pulses');
    } on UnsupportedError {
      // Expected.
    }
    final cue = ThemeFeedbackCue(sound: sounds.last, haptic: custom);
    check(
      cue.withSound(null).sound == null && cue.withSound(null).haptic == custom,
      'axis reset',
    );
    check(
      cue.withHaptic(null).haptic == null &&
          cue.withHaptic(null).sound == sounds.last,
      'other axis preserved',
    );
  },
  'strict unknown, null and mode-crossed fields reject': () {
    for (final bad in <Map<String, Object?>>[
      {},
      {'mode': null},
      {'mode': 'unknown'},
      {'mode': 'system', 'volumePermille': 100},
      {'mode': 'off', 'clip': 'a' * 64},
      {'mode': 'builtIn', 'earcon': 'remote', 'volumePermille': 500},
      {'mode': 'builtIn', 'earcon': 'tick'},
      {'mode': 'builtIn', 'earcon': 'tick', 'volumePermille': true},
      {'mode': 'builtIn', 'earcon': 'tick', 'volumePermille': -1},
      {'mode': 'builtIn', 'earcon': 'tick', 'volumePermille': 1001},
      {'mode': 'builtIn', 'earcon': 'tick', 'volumePermille': 1.0},
      {'mode': 'clip', 'sha256': 'A' * 64, 'volumePermille': 500},
      {'mode': 'clip', 'sha256': 'a' * 63, 'volumePermille': 500},
      {'mode': 'clip', 'sha256': "${'a' * 63}\n", 'volumePermille': 500},
      {
        'mode': 'clip',
        'sha256': 'https://example.test/clip',
        'volumePermille': 500,
      },
    ]) {
      rejects(() => ThemeFeedbackSound.fromJson(bad), 'malformed sound');
    }
    for (final bad in <Map<String, Object?>>[
      {},
      {'mode': 'system', 'preset': 'selection'},
      {'mode': 'off', 'pattern': []},
      {'mode': 'preset', 'preset': 'alarm'},
      {'mode': 'preset', 'preset': null},
      {'mode': 'pattern', 'pulses': null},
      {'mode': 'pattern', 'pulses': {}},
      {'mode': 'pattern', 'pulses': []},
      {
        'mode': 'pattern',
        'pulses': {
          'p2': {'durationMs': 1, 'gapAfterMs': 0, 'amplitudePermille': 1},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          for (var i = 1; i <= 4; i++)
            'p$i': {'durationMs': 1, 'gapAfterMs': 1, 'amplitudePermille': 1},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 181, 'gapAfterMs': 0, 'amplitudePermille': 100},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 0, 'gapAfterMs': 0, 'amplitudePermille': 100},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': true, 'gapAfterMs': 0, 'amplitudePermille': 100},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 10, 'gapAfterMs': 0, 'amplitudePermille': 0},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 10, 'gapAfterMs': 0, 'amplitudePermille': 1001},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 10, 'gapAfterMs': 1, 'amplitudePermille': 100},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {
            'durationMs': 10,
            'gapAfterMs': 0,
            'amplitudePermille': 100,
            'repeat': true,
          },
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 100, 'gapAfterMs': 1, 'amplitudePermille': 100},
          'p2': {'durationMs': 80, 'gapAfterMs': 0, 'amplitudePermille': 100},
        },
      },
      {
        'mode': 'pattern',
        'pulses': {
          'p1': {'durationMs': 50, 'gapAfterMs': 0, 'amplitudePermille': 100},
          'p2': {'durationMs': 40, 'gapAfterMs': 0, 'amplitudePermille': 100},
        },
      },
    ]) {
      rejects(() => ThemeFeedbackHaptic.fromJson(bad), 'malformed haptic');
    }
    rejects(
      () => ThemeFeedbackCue.fromJson({'sound': null}),
      'null is not inheritance',
    );
    rejects(
      () => ThemeFeedbackCue.fromJson({'enabled': true}),
      'no portable activation',
    );
    rejects(() => ThemeFeedbackCue.fromJson({'haptic': 'off'}), 'not object');
    final boundary = ThemeFeedbackHaptic.pattern([
      ThemeFeedbackPulse(durationMs: 1, gapAfterMs: 1, amplitudePermille: 1),
      ThemeFeedbackPulse(durationMs: 1, gapAfterMs: 1, amplitudePermille: 1000),
      ThemeFeedbackPulse(
        durationMs: 176,
        gapAfterMs: 0,
        amplitudePermille: 700,
      ),
    ]);
    check(boundary.pulses.length == 3, '180ms and 3 pulses inclusive');
  },
  'clip descriptor exact size, digest, canonical alphabet and pad bits': () {
    final low = ThemeFeedbackClip.fromJson(clipFixture());
    final high = ThemeFeedbackClip.fromJson(clipFixture(samples: 12000));
    check(low.bytes == 1004 && low.sampleCount == 480, '20ms minimum');
    check(high.bytes == 24044 && high.sampleCount == 12000, '500ms maximum');
    check(
      ThemeFeedbackClip.fromJson(low.toJson()) == low,
      'descriptor equality',
    );
    check(
      ThemeFeedbackClip.fromJson(low.toJson()).hashCode == low.hashCode,
      'descriptor hash',
    );
    final valid = clipFixture();
    for (final change in <Map<String, Object?>>[
      {'mimeType': 'audio/mpeg'},
      {'sha256': 'A' * 64},
      {'sampleCount': 479},
      {'sampleCount': 12001},
      {'sampleCount': 480.0},
      {'bytes': 1005},
      {'data': 'A' * 1340},
      {'data': '${(valid['data'] as String).substring(0, 1338)}B='},
      {'data': '${(valid['data'] as String).substring(0, 1339)}\n'},
      {'data': '${(valid['data'] as String).substring(0, 1339)}/'},
      {'filename': 'myclip.wav'},
    ]) {
      rejects(
        () => ThemeFeedbackClip.fromJson({...valid, ...change}),
        'descriptor rejection',
      );
    }
    final onePad = valid['data'] as String;
    check(onePad.endsWith('A='), 'fixture pad');
    // 1006 bytes has two pad characters. Reject non-zero pad bits there too.
    final twoPadFixture = clipFixture(samples: 481);
    final twoPad = twoPadFixture['data'] as String;
    check(twoPad.endsWith('A=='), 'two pad fixture');
    rejects(
      () => ThemeFeedbackClip.fromJson({
        ...twoPadFixture,
        'data': '${twoPad.substring(0, twoPad.length - 3)}B==',
      }),
      'noncanonical two pad',
    );
  },
  'references, bounds, sparse reset and collection immutability': () {
    final clip = ThemeFeedbackClip.fromJson(clipFixture());
    final id = clip.sha256;
    final action = ThemeFeedbackAction.homeConnect;
    final cue = ThemeFeedbackCue(
      sound: ThemeFeedbackSound.clip(id, volumePermille: 100),
    );
    rejects(
      () => ThemeFeedback(actions: {action: cue}),
      'unresolved action clip',
    );
    rejects(() => ThemeFeedback(defaults: cue), 'unresolved default clip');
    rejects(
      () => ThemeFeedback(groups: {ThemeFeedbackGroup.home: cue}),
      'unresolved group clip',
    );
    rejects(() => ThemeFeedback(clips: {'b' * 64: clip}), 'hash key mismatch');
    final source = {id: clip};
    final accepted = ThemeFeedback(clips: source);
    source.clear();
    final selected = accepted.withAction(action, cue);
    check(selected.clips[id] == clip, 'immutable clip map');
    check(
      selected.withClip(clip) == selected,
      'same hash exact descriptor dedupe',
    );
    rejects(
      () => selected.withClip(
        ThemeFeedbackClip.fromJson(clipFixture(samples: 481)),
      ),
      'collision cannot overwrite',
    );
    rejects(
      () => selected.withoutClip(id),
      'referenced clip cannot be dropped',
    );
    final cleared = selected
        .withAction(action, const ThemeFeedbackCue())
        .withoutClip(id);
    check(cleared.isEmpty, 'clear override and clip');
    check(
      selected == ThemeFeedback.fromJson(selected.toJson()),
      'sparse equality',
    );
    check(
      selected.hashCode == ThemeFeedback.fromJson(selected.toJson()).hashCode,
      'sparse hash',
    );
    try {
      selected.actions.clear();
      throw StateError('mutable overrides');
    } on UnsupportedError {
      // Expected.
    }
    final min24 = <String, ThemeFeedbackClip>{};
    final max21 = <String, ThemeFeedbackClip>{};
    for (var code = 0; code < 24; code++) {
      // Distinct 64-digit lowercase hexadecimal identifiers.
      final sha = code.toRadixString(16).padLeft(64, '0');
      final small = ThemeFeedbackClip.fromJson({
        ...clipFixture(),
        'sha256': sha,
      });
      final big = ThemeFeedbackClip.fromJson({
        ...clipFixture(samples: 12000),
        'sha256': sha,
      });
      min24[sha] = small;
      if (max21.length < 21) max21[sha] = big;
    }
    check(
      min24.length == 24 && ThemeFeedback(clips: min24).clips.length == 24,
      'clip count max',
    );
    check(ThemeFeedback(clips: max21).clips.length == 21, 'under byte cap');
    const exactRemainingSamples =
        (ThemeFeedback.maxTotalClipBytes -
            21 * ThemeFeedbackClip.maxBytes -
            ThemeFeedbackClip.headerBytes) ~/
        2;
    final exact = ThemeFeedback(
      clips: {
        ...max21,
        id: ThemeFeedbackClip.fromJson(
          clipFixture(samples: exactRemainingSamples),
        ),
      },
    );
    check(
      exact.clips.values.fold<int>(0, (total, clip) => total + clip.bytes) ==
          512 * 1024,
      'aggregate cap inclusive',
    );
    rejects(
      () => ThemeFeedback(
        clips: {
          ...max21,
          id: ThemeFeedbackClip.fromJson(
            clipFixture(samples: exactRemainingSamples + 1),
          ),
        },
      ),
      'one sample above aggregate cap',
    );
    rejects(() => ThemeFeedback(clips: {...min24, id: clip}), 'over count max');
    rejects(
      () => ThemeFeedback(
        clips: {
          ...max21,
          id: ThemeFeedbackClip.fromJson(clipFixture(samples: 12000)),
        },
      ),
      'over total audio byte cap',
    );
  },
  'unknown IDs and malformed sparse maps reject at every depth': () {
    for (final bad in <Map<String, Object?>>[
      {},
      {...emptyFeedback(), 'trust': true},
      {...emptyFeedback(), 'defaults': null},
      {...emptyFeedback(), 'groups': []},
      {
        ...emptyFeedback(),
        'actions': {
          'unknown.tap': {
            'sound': {'mode': 'off'},
          },
        },
      },
      {
        ...emptyFeedback(),
        'actions': {'home.connect': {}},
      },
      {
        ...emptyFeedback(),
        'groups': {'home': {}},
      },
      {
        ...emptyFeedback(),
        'groups': {
          'unknown': {
            'haptic': {'mode': 'off'},
          },
        },
      },
      {
        ...emptyFeedback(),
        'clips': {'a' * 64: null},
      },
      {
        ...emptyFeedback(),
        'clips': {'b' * 64: clipFixture()},
      },
    ]) {
      rejects(() => ThemeFeedback.fromJson(bad), 'invalid feedback');
    }
    rejects(
      () => ThemeFeedback(
        actions: {ThemeFeedbackAction.homeConnect: const ThemeFeedbackCue()},
      ),
      'empty typed action',
    );
    rejects(
      () => ThemeFeedback(
        groups: {ThemeFeedbackGroup.home: const ThemeFeedbackCue()},
      ),
      'empty typed group',
    );
  },
  'promote to v3 only for feedback and preserve version across reset and edits':
      () {
        final legacy = ThemeProfile.fromJson(fixture());
        final personalized = ThemeProfile.fromJson(v2Fixture());
        final feedback = ThemeFeedback(
          defaults: const ThemeFeedbackCue(sound: ThemeFeedbackSound.off()),
        );
        check(
          legacy.feedback.isEmpty && personalized.feedback.isEmpty,
          'old feedback empty',
        );
        check(
          ThemeProfile.maxFeedbackManifestBytes == 4 * 1024 * 1024,
          'v3 cap separate',
        );
        final promoted = personalized.copyWith(feedback: feedback);
        check(promoted.wireSchemaVersion == 3, 'v2 promotes to v3');
        check(
          promoted.personalization == personalized.personalization,
          'v2 content retained',
        );
        check(
          legacy.copyWith(feedback: feedback).wireSchemaVersion == 3,
          'v1 promotes directly',
        );
        check(
          promoted.copyWith(name: 'Rename').wireSchemaVersion == 3,
          'rename retains v3',
        );
        final reset = promoted.copyWith(
          feedback: ThemeFeedback.empty,
          personalization: ThemePersonalization.empty,
        );
        check(
          reset.wireSchemaVersion == 3 && reset.feedback.isEmpty,
          'reset sticky v3',
        );
        check(
          reset.toJson().containsKey('personalization') &&
              reset.toJson().containsKey('feedback'),
          'required v3 fields',
        );
        check(
          promoted == ThemeProfile.fromJson(promoted.toJson()),
          'full profile roundtrip',
        );
        check(
          promoted.hashCode ==
              ThemeProfile.fromJson(promoted.toJson()).hashCode,
          'full profile hash',
        );
        rejects(
          () => promoted.exportLegacyV1(acceptPersonalizationLoss: true),
          'feedback loss separate opt-in',
        );
        final downgraded = promoted.exportLegacyV1(
          acceptPersonalizationLoss: true,
          acceptFeedbackLoss: true,
        );
        check(
          downgraded.wireSchemaVersion == 1 &&
              downgraded.feedback.isEmpty &&
              downgraded.personalization.isEmpty,
          'explicit downgrade',
        );
        rejects(
          () => ThemeProfile(
            name: legacy.name,
            appearance: legacy.appearance,
            light: legacy.light,
            dark: legacy.dark,
            feedback: feedback,
            wireSchemaVersion: 2,
          ),
          'cannot force old schema with feedback',
        );
      },
};

void main() {
  var failures = 0;
  for (final item in feedbackCases.entries) {
    try {
      item.value();
      stdout.writeln('PASS ${item.key}');
    } catch (error) {
      failures++;
      stderr.writeln('FAIL ${item.key}: $error');
    }
  }
  if (failures != 0) exitCode = 1;
}
