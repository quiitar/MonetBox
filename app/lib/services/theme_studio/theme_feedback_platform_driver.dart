import 'dart:async';

import 'package:flutter/services.dart';

import '../../models/theme_feedback.dart';
import '../../vpn/platform_channels.dart';
import 'portable_theme_codec.dart';
import 'theme_feedback_dispatcher.dart';
import 'theme_feedback_stock_clips.dart';

/// Capability observation is not permission. Unknown native answers stay
/// unknown; the dispatcher and native playback independently gate effects.
final class ThemeFeedbackNativeCapabilities {
  const ThemeFeedbackNativeCapabilities({
    this.systemSoundEnabled,
    this.systemHapticEnabled,
    this.audibleSoundVolume,
    this.soundSupported,
    this.hapticSupported,
    this.ringer = ThemeFeedbackRinger.unknown,
    this.dndClear,
  });

  final bool? systemSoundEnabled;
  final bool? systemHapticEnabled;
  final bool? audibleSoundVolume;
  final bool? soundSupported;
  final bool? hapticSupported;
  final ThemeFeedbackRinger ringer;
  final bool? dndClear;

  factory ThemeFeedbackNativeCapabilities.fromWire(Object? raw) {
    if (raw is! Map) return const ThemeFeedbackNativeCapabilities();
    bool? flag(String name) => raw[name] is bool ? raw[name] as bool : null;
    final ringer = switch (raw['ringer']) {
      'normal' => ThemeFeedbackRinger.normal,
      'vibrate' => ThemeFeedbackRinger.vibrate,
      'silent' => ThemeFeedbackRinger.silent,
      _ => ThemeFeedbackRinger.unknown,
    };
    return ThemeFeedbackNativeCapabilities(
      systemSoundEnabled: flag('systemSoundEnabled'),
      systemHapticEnabled: flag('systemHapticEnabled'),
      audibleSoundVolume: flag('audibleSoundVolume'),
      soundSupported: flag('soundSupported'),
      hapticSupported: flag('hapticSupported'),
      ringer: ringer,
      dndClear: flag('dndClear'),
    );
  }

  ThemeFeedbackEnvironment environment({
    required bool foreground,
    required bool routeVisible,
    required bool soundMasterEnabled,
    required bool hapticMasterEnabled,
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
}

/// Immediate delivery adapter for accepted gestures. Preparation is a separate
/// explicit trusted scope action; no tap starts loading, waits for media,
/// retries, queues, falls back or plays after scope invalidation. The native
/// side independently verifies bounded PCM and the real device state.
final class ThemeFeedbackPlatformDriver implements ThemeFeedbackDriver {
  ThemeFeedbackPlatformDriver({required this.clock});
  final ThemeFeedbackClock clock;
  static const _channel = MethodChannel(PlatformChannels.themeFeedback);
  static const _policyReplyBudget = Duration(milliseconds: 500);
  static const _prepareReplyBudget = Duration(seconds: 2);
  int _generation = -1;
  int _nonce = 0;
  int _lastSerial = 0;
  // Legacy-only navigation has no native bank to cancel. Once preparation
  // has ever been initiated, however, even a failed or in-flight handshake
  // may own native state, so every later invalidation must still reach it.
  bool _nativeScopeTouched = false;
  (int nativeMs, int receiptMicros)? _sync;

  @override
  void invalidate(int generation) {
    if (generation < _generation || generation < 0) return;
    if (generation > _generation) _lastSerial = 0;
    _generation = generation;
    _nonce++;
    _sync = null;
    // Invalidate Dart synchronously before any native reply. Channel method
    // calls are FIFO; native additionally rejects out-of-order generations.
    if (_nativeScopeTouched) unawaited(_nativeInvalidate(generation));
  }

  static Future<void> _nativeInvalidate(int generation) async {
    try {
      await _channel
          .invokeMethod<Object?>('invalidate', {'generation': generation})
          .timeout(_policyReplyBudget);
    } catch (_) {
      // A detached/missing plugin cannot revive the local invalidation.
    }
  }

  /// Starts verified preload for this scope. The returned native timestamp is
  /// sampled before receipt, so translating Dart expiry with that sample is
  /// conservative even if the response woke Dart late. Ready means the
  /// scope/clock is synchronized, NOT that any specific clip has loaded.
  Future<ThemeFeedbackNativeCapabilities?> prepare(
    int generation,
    Map<String, ThemeFeedbackClip> clips, {
    bool preloadSounds = true,
  }) async {
    if (generation < _generation || generation < 0) return null;
    // Set before the initial invalidate and before any await. The flag is
    // deliberately never reset: revocation of a pending native prepare must
    // not depend on getting a successful prepare response first.
    _nativeScopeTouched = true;
    invalidate(generation);
    final nonce = _nonce;
    // When the trusted device-local sound master is off, prepare an empty
    // bank solely to synchronize scope/clock for haptics. Do not retain, hash,
    // generate or send any sound assets (including stock PCM) in this epoch.
    if (preloadSounds && clips.length > ThemeFeedback.maxClips) return null;
    final snapshot = preloadSounds
        ? Map<String, ThemeFeedbackClip>.of(clips)
        : const <String, ThemeFeedbackClip>{};
    final bytes = <String, Uint8List>{
      if (preloadSounds)
        for (final earcon in ThemeFeedbackEarcon.values)
          'stock:${earcon.name}': ThemeFeedbackStockClips.bytes(earcon),
    };
    var total = 0;
    try {
      for (final entry in snapshot.entries) {
        if (entry.key != entry.value.sha256) return null;
        total += entry.value.bytes;
        if (total > ThemeFeedback.maxTotalClipBytes) return null;
        bytes[entry.key] = await PortableThemeCodec.verifiedSoundBytes(
          entry.value,
        );
        if (!_current(generation, nonce)) return null;
      }
      if (!_current(generation, nonce)) return null;
      final raw = await _channel
          .invokeMethod<Object?>('prepare', {
            'generation': generation,
            'clips': bytes,
          })
          .timeout(_prepareReplyBudget);
      final receipt = clock.nowMicros;
      if (!_current(generation, nonce)) return null;
      if (raw is! Map || raw['status'] != 'ready' || raw['elapsedMs'] is! int) {
        invalidate(generation);
        return null;
      }
      final native = raw['elapsedMs'] as int;
      if (native < 0 || receipt < 0) {
        invalidate(generation);
        return null;
      }
      _sync = (native, receipt);
      return ThemeFeedbackNativeCapabilities.fromWire(raw['capabilities']);
    } catch (_) {
      // Verification/platform/response timeout must not leave an unconfirmed
      // native bank prepared. No alternative player, retry or fallback.
      if (_current(generation, nonce)) invalidate(generation);
      return null;
    }
  }

  bool _current(int generation, int nonce) =>
      generation == _generation && nonce == _nonce;

  Future<ThemeFeedbackNativeCapabilities> refreshCapabilities() async {
    try {
      return ThemeFeedbackNativeCapabilities.fromWire(
        await _channel
            .invokeMethod<Object?>('capabilities')
            .timeout(_policyReplyBudget),
      );
    } catch (_) {
      return const ThemeFeedbackNativeCapabilities();
    }
  }

  ThemeFeedbackDriverResult _both(
    ThemeFeedbackDelivery delivery,
    ThemeFeedbackChannelResult result,
  ) => ThemeFeedbackDriverResult(
    sound: delivery.sound == null
        ? ThemeFeedbackChannelResult.notRequested
        : result,
    haptic: delivery.haptic == null
        ? ThemeFeedbackChannelResult.notRequested
        : result,
  );

  ThemeFeedbackChannelResult _axis(Object? raw, bool requested) {
    if (!requested) return ThemeFeedbackChannelResult.notRequested;
    for (final value in ThemeFeedbackChannelResult.values) {
      if (raw == value.name) return value;
    }
    return ThemeFeedbackChannelResult.failed;
  }

  static int _floorMillis(int micros) {
    final quotient = micros ~/ 1000;
    return micros < 0 && micros % 1000 != 0 ? quotient - 1 : quotient;
  }

  @override
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery) async {
    if (delivery.generation != _generation || delivery.serial <= _lastSerial) {
      return _both(delivery, ThemeFeedbackChannelResult.blocked);
    }
    // Consume every accepted delivery at most once, even when unprepared.
    _lastSerial = delivery.serial;
    final now = clock.nowMicros;
    if (now < delivery.issuedAtMicros || now >= delivery.expiresAtMicros) {
      return _both(delivery, ThemeFeedbackChannelResult.blocked);
    }
    final sync = _sync;
    if (sync == null) {
      return _both(delivery, ThemeFeedbackChannelResult.unready);
    }
    final (nativeMs, receiptMicros) = sync;
    if (now < receiptMicros) {
      return _both(delivery, ThemeFeedbackChannelResult.blocked);
    }
    if (delivery.sound == null && delivery.haptic == null) {
      return const ThemeFeedbackDriverResult();
    }
    // Both endpoints use the same conservative native elapsed mapping. Dart
    // ~/ truncates toward zero, which would move negative fractional issue
    // offsets *forward* by a millisecond across a focus boundary. Floor both.
    final nativeIssued =
        nativeMs + _floorMillis(delivery.issuedAtMicros - receiptMicros);
    final nativeExpiry =
        nativeMs + _floorMillis(delivery.expiresAtMicros - receiptMicros);
    if (nativeIssued < 0 ||
        nativeExpiry <= nativeIssued ||
        nativeExpiry - nativeIssued >
            ThemeFeedbackDispatcher.activationBudget.inMilliseconds) {
      return _both(delivery, ThemeFeedbackChannelResult.blocked);
    }
    final nonce = _nonce;
    final remaining = delivery.expiresAtMicros - now;
    final replyBudget = Duration(
      microseconds:
          remaining > ThemeFeedbackDispatcher.activationBudget.inMicroseconds
          ? ThemeFeedbackDispatcher.activationBudget.inMicroseconds
          : remaining,
    );
    try {
      final raw = await _channel
          .invokeMethod<Object?>('play', {
            'generation': delivery.generation,
            'serial': delivery.serial,
            'issuedAtMs': nativeIssued,
            'expiresAtMs': nativeExpiry,
            if (delivery.sound != null) 'sound': delivery.sound!.toJson(),
            if (delivery.haptic != null) 'haptic': delivery.haptic!.toJson(),
          })
          .timeout(replyBudget);
      if (!_current(delivery.generation, nonce)) {
        return _both(delivery, ThemeFeedbackChannelResult.blocked);
      }
      if (raw is! Map) {
        return _both(delivery, ThemeFeedbackChannelResult.failed);
      }
      return ThemeFeedbackDriverResult(
        sound: _axis(raw['sound'], delivery.sound != null),
        haptic: _axis(raw['haptic'], delivery.haptic != null),
      );
    } on TimeoutException {
      // A detached/wedged plugin must never permanently hold an accepted
      // axis in-flight. The native elapsed deadline remains authoritative;
      // a late response is ignored and can never trigger replay.
      return _both(
        delivery,
        _current(delivery.generation, nonce)
            ? ThemeFeedbackChannelResult.unready
            : ThemeFeedbackChannelResult.blocked,
      );
    } on MissingPluginException {
      return _both(delivery, ThemeFeedbackChannelResult.unsupported);
    } catch (_) {
      return _both(delivery, ThemeFeedbackChannelResult.failed);
    }
  }
}
