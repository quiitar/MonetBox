import 'dart:async';
import 'dart:math' as math;

import '../../models/theme_feedback.dart';

/// The native adapter shares this exact monotonic clock to translate a short
/// expiry to native elapsed time during a successful prepare handshake.
abstract interface class ThemeFeedbackClock {
  int get nowMicros;
}

final class StopwatchThemeFeedbackClock implements ThemeFeedbackClock {
  final Stopwatch _watch = Stopwatch()..start();

  @override
  int get nowMicros => _watch.elapsedMicroseconds;
}

enum ThemeFeedbackRinger { normal, vibrate, silent, unknown }

/// A cached, conservative snapshot. The driver MUST independently recheck the
/// actual native foreground/system policy immediately before each effect.
/// Unknown capability/OS permission denies custom output, never falls back to
/// an unexpected speaker or motor. Reduced motion is deliberately absent.
final class ThemeFeedbackEnvironment {
  const ThemeFeedbackEnvironment({
    this.foreground = false,
    this.routeVisible = false,
    this.soundMasterEnabled = true,
    this.hapticMasterEnabled = true,
    this.systemSoundEnabled,
    this.systemHapticEnabled,
    this.audibleSoundVolume,
    this.soundSupported,
    this.hapticSupported,
    this.ringer = ThemeFeedbackRinger.unknown,
    this.dndClear,
  });

  final bool foreground;
  final bool routeVisible;
  final bool soundMasterEnabled;
  final bool hapticMasterEnabled;
  final bool? systemSoundEnabled;
  final bool? systemHapticEnabled;
  final bool? audibleSoundVolume;
  final bool? soundSupported;
  final bool? hapticSupported;
  final ThemeFeedbackRinger ringer;
  final bool? dndClear;

  bool get visible => foreground && routeVisible;

  (
    bool,
    bool,
    bool,
    bool,
    bool?,
    bool?,
    bool?,
    bool?,
    bool?,
    ThemeFeedbackRinger,
    bool?,
  )
  get _value => (
    foreground,
    routeVisible,
    soundMasterEnabled,
    hapticMasterEnabled,
    systemSoundEnabled,
    systemHapticEnabled,
    audibleSoundVolume,
    soundSupported,
    hapticSupported,
    ringer,
    dndClear,
  );

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackEnvironment && other._value == _value;
  @override
  int get hashCode => _value.hashCode;
}

/// Local, trusted runtime state supplied by the existing consent/provider
/// owner. Portable feedback is only a proposal. Route/activation identities
/// must change when their actual local selection ends, even for equal data.
final class ThemeFeedbackSession {
  const ThemeFeedbackSession({
    this.proposal,
    this.approved = false,
    this.activationToken,
    this.routeToken,
    this.previewToken,
    this.environment = const ThemeFeedbackEnvironment(),
  });

  final ThemeFeedback? proposal;
  final bool approved;
  final Object? activationToken;
  final Object? routeToken;
  final Object? previewToken;
  final ThemeFeedbackEnvironment environment;

  ThemeFeedback? get activeProposal =>
      approved && activationToken != null ? proposal : null;
  bool get visible => routeToken != null && environment.visible;

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackSession &&
      other.proposal == proposal &&
      other.approved == approved &&
      other.activationToken == activationToken &&
      other.routeToken == routeToken &&
      other.previewToken == previewToken &&
      other.environment == environment;

  @override
  int get hashCode => Object.hash(
    proposal,
    approved,
    activationToken,
    routeToken,
    previewToken,
    environment,
  );
}

enum ThemeFeedbackOrigin { activation, completion, preview }

enum ThemeFeedbackChannelResult {
  notRequested,
  played,
  blocked,
  unsupported,
  unready,
  busy,
  failed,
}

final class ThemeFeedbackDriverResult {
  const ThemeFeedbackDriverResult({
    this.sound = ThemeFeedbackChannelResult.notRequested,
    this.haptic = ThemeFeedbackChannelResult.notRequested,
  });

  final ThemeFeedbackChannelResult sound;
  final ThemeFeedbackChannelResult haptic;
}

/// One bounded delivery, not a command queue. Null axes stay silent. There
/// are no filenames, decoded bytes or arbitrary resources here. The owner
/// has already resolved typed cues and the driver maps only those values.
final class ThemeFeedbackDelivery {
  const ThemeFeedbackDelivery._({
    required this.generation,
    required this.serial,
    required this.issuedAtMicros,
    required this.expiresAtMicros,
    required this.origin,
    this.action,
    this.sound,
    this.haptic,
  });

  final int generation;
  final int serial;
  final int issuedAtMicros;
  final int expiresAtMicros;
  final ThemeFeedbackOrigin origin;
  final ThemeFeedbackAction? action;
  final ThemeFeedbackSound? sound;
  final ThemeFeedbackHaptic? haptic;
}

abstract interface class ThemeFeedbackDriver {
  /// Invalidate the local adapter synchronously and stop the native scope;
  /// an asynchronous platform cleanup must not permit late playback. A new
  /// generation stays unready until its native scope/clock is synchronized.
  void invalidate(int generation);

  /// Send now or drop. Never enqueue, retry, preload-on-tap or play after
  /// expiry, native foreground loss, policy denial or invalidation. The
  /// response only describes what the native driver actually accepted.
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery);
}

enum ThemeFeedbackDispatchStatus {
  legacy, // No custom owner; caller retains the original platform behavior.
  accepted, // One decision; each channel's result is authoritative.
  rejected, // Not a legal or enabled user activation.
  stale, // Old scene/token/deadline. Never replay.
}

final class ThemeFeedbackDispatchResult {
  const ThemeFeedbackDispatchResult(
    this.status, {
    this.output = const ThemeFeedbackDriverResult(),
  });

  final ThemeFeedbackDispatchStatus status;
  final ThemeFeedbackDriverResult output;
}

/// An opaque, one-use receipt minted only at an actually accepted input.
/// Callers keep it only when they own the true user completion afterwards.
/// Native model/auto events cannot manufacture one.
final class ThemeFeedbackActivation {
  ThemeFeedbackActivation._({
    required Object owner,
    required this.action,
    required this.generation,
    required this.serial,
    required this.issuedAtMicros,
    required this.expiresAtMicros,
    required ThemeFeedbackCue stock,
  }) : _owner = owner,
       _stock = stock;

  final Object _owner;
  final ThemeFeedbackCue _stock;
  final ThemeFeedbackAction action;
  final int generation;
  final int serial;
  final int issuedAtMicros;
  final int expiresAtMicros;
  bool _consumed = false;
  bool _acceptedDecision = false;
  bool _completed = false;
}

/// The pure accepted-action dispatcher. It does not import widgets, settings,
/// controllers, platform channels or a media decoder. Application bindings
/// must refresh the current trusted session before each interaction. This
/// class has no timers, no background playback and no queued work.
final class ThemeFeedbackDispatcher {
  ThemeFeedbackDispatcher({
    required ThemeFeedbackDriver driver,
    ThemeFeedbackClock? clock,
  }) : _driver = driver,
       clock = clock ?? StopwatchThemeFeedbackClock();

  static const activationBudget = Duration(milliseconds: 180);
  static const completionBudget = Duration(seconds: 30);
  static const cooldown = Duration(milliseconds: 100);

  final ThemeFeedbackDriver _driver;
  final ThemeFeedbackClock clock;
  ThemeFeedbackSession _session = const ThemeFeedbackSession();
  int _generation = 0;
  int _serial = 0;
  int _lastDecision = 0;
  int _soundNext = 0;
  int _hapticNext = 0;
  int? _soundInFlight;
  int? _hapticInFlight;
  bool _disposed = false;

  int get generation => _generation;
  bool get isDisposed => _disposed;
  ThemeFeedbackSession get session => _session;

  void setSession(ThemeFeedbackSession session) {
    if (_disposed || _session == session) return;
    _session = session;
    cancelPending();
  }

  /// Profile/mode/master/route/draft change and app pause all take this
  /// path. Keep cooldown across epochs so repeated scene changes cannot
  /// bypass the hard rate limit.
  void cancelPending() {
    if (_disposed) return;
    _generation++;
    _soundInFlight = null;
    _hapticInFlight = null;
    try {
      _driver.invalidate(_generation);
    } catch (_) {
      // Driver contract still requires no output until a prepared new scope;
      // a failed cleanup never causes a legacy replay or blocks an app tap.
    }
  }

  void dispose() {
    if (_disposed) return;
    cancelPending();
    _disposed = true;
  }

  ThemeFeedbackCue _resolved(
    ThemeFeedbackAction action,
    ThemeFeedbackCue stock,
  ) {
    if (!stock.isComplete) {
      throw ArgumentError('The actual owner must specify both stock channels');
    }
    return _session.activeProposal?.resolve(action, stock: stock) ?? stock;
  }

  /// Whether this action differs from its *actual* stock cue. App
  /// master gating is separate: an unchanged stock cue should retain the
  /// platform owner's still-enabled channels, even if a custom bank is cold.
  bool hasCustomOverride(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
  }) => !_disposed && _resolved(action, stock) != stock;

  /// Accept an inherited stock interaction whose existing owner has already
  /// retained/suppressed each local master channel. No native driver call.
  /// A receipt still supports a separately opted-in truthful user terminal.
  ThemeFeedbackActivation? acceptLegacy(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
    bool accepted = true,
    bool enabled = true,
  }) {
    if (hasCustomOverride(action, stock: stock)) return null;
    final receipt = begin(
      action,
      stock: stock,
      accepted: accepted,
      enabled: enabled,
    );
    if (receipt == null ||
        !_current(receipt.generation, receipt.expiresAtMicros) ||
        !_claim(receipt.serial)) {
      return null;
    }
    receipt._consumed = true;
    receipt._acceptedDecision = true;
    return receipt;
  }

  /// True even for an overridden action whose result will be silent. The
  /// widget skips only its own overlapping stock feedback, not its callback.
  /// Unapproved/empty profiles preserve the original owner exactly.
  bool ownsAction(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
  }) {
    if (_disposed) return false;
    final resolved = _resolved(action, stock);
    final policy = _session.environment;
    return resolved != stock ||
        (!policy.soundMasterEnabled && _hasSound(stock.sound)) ||
        (!policy.hapticMasterEnabled && _hasHaptic(stock.haptic));
  }

  ThemeFeedbackActivation? begin(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
    bool accepted = true,
    bool enabled = true,
  }) {
    if (_disposed ||
        !accepted ||
        !enabled ||
        !_session.visible ||
        action.requiresUserInitiatedCompletion) {
      return null;
    }
    if (!stock.isComplete) {
      throw ArgumentError('The actual owner must specify both stock channels');
    }
    final now = clock.nowMicros;
    return ThemeFeedbackActivation._(
      owner: this,
      action: action,
      generation: _generation,
      serial: ++_serial,
      issuedAtMicros: now,
      expiresAtMicros: now + activationBudget.inMicroseconds,
      stock: stock,
    );
  }

  /// Common non-blocking owner seam. The app action runs independently; this
  /// only records the already-accepted interaction and optionally emits.
  /// A receipt can be retained for a truly user-initiated terminal outcome.
  ThemeFeedbackActivation? accept(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
    bool accepted = true,
    bool enabled = true,
  }) {
    final receipt = begin(
      action,
      stock: stock,
      accepted: accepted,
      enabled: enabled,
    );
    if (receipt != null) unawaited(dispatch(receipt));
    return receipt;
  }

  bool _current(int generation, int deadline) =>
      !_disposed &&
      generation == _generation &&
      _session.visible &&
      clock.nowMicros <= deadline;

  bool _claim(int serial) {
    if (serial <= _lastDecision) return false;
    _lastDecision = serial;
    return true;
  }

  Future<ThemeFeedbackDispatchResult> dispatch(
    ThemeFeedbackActivation receipt,
  ) async {
    if (!identical(receipt._owner, this) || receipt._consumed) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.rejected,
      );
    }
    receipt._consumed = true;
    if (!_current(receipt.generation, receipt.expiresAtMicros) ||
        !_claim(receipt.serial)) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    receipt._acceptedDecision = true;
    return _decision(
      action: receipt.action,
      stock: receipt._stock,
      generation: receipt.generation,
      serial: receipt.serial,
      issued: receipt.issuedAtMicros,
      expires: receipt.expiresAtMicros,
      origin: ThemeFeedbackOrigin.activation,
    );
  }

  /// Only the UI owner of a real user start can use this seam. A native
  /// status update, auto reconnect, failure or unrelated operation cannot
  /// be represented as this user's accepted terminal action.
  Future<ThemeFeedbackDispatchResult> complete(
    ThemeFeedbackActivation receipt,
    ThemeFeedbackAction outcome, {
    required ThemeFeedbackCue stock,
    required bool verifiedUserOutcome,
  }) async {
    final expected = switch (receipt.action) {
      ThemeFeedbackAction.homeConnect => ThemeFeedbackAction.homeConnected,
      ThemeFeedbackAction.homeDisconnect =>
        ThemeFeedbackAction.homeDisconnected,
      _ => null,
    };
    if (!verifiedUserOutcome ||
        !identical(receipt._owner, this) ||
        !receipt._acceptedDecision ||
        receipt._completed ||
        expected != outcome ||
        !outcome.requiresUserInitiatedCompletion) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.rejected,
      );
    }
    receipt._completed = true;
    if (!_current(
      receipt.generation,
      receipt.issuedAtMicros + completionBudget.inMicroseconds,
    )) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    final now = clock.nowMicros;
    final serial = ++_serial;
    _claim(serial);
    return _decision(
      action: outcome,
      stock: stock,
      generation: _generation,
      serial: serial,
      issued: now,
      expires: now + activationBudget.inMicroseconds,
      origin: ThemeFeedbackOrigin.completion,
    );
  }

  /// Deliberate one-shot draft audition only. No proposal activation, no
  /// persistence and no hidden implicit stock cue on an unspecified axis.
  Future<ThemeFeedbackDispatchResult> audition({
    required Object previewToken,
    required ThemeFeedbackCue cue,
    ThemeFeedback? draft,
    int? deadlineMicros,
  }) async {
    if (_disposed ||
        !_session.visible ||
        previewToken != _session.previewToken) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    final now = clock.nowMicros;
    // Preparing media may consume the explicit button press budget. Never
    // restart that user's deadline simply because a decoder completed.
    final ownDeadline = now + activationBudget.inMicroseconds;
    final expires = math.min(ownDeadline, deadlineMicros ?? ownDeadline);
    if (expires <= now) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    final serial = ++_serial;
    _claim(serial);
    return _deliver(
      cue,
      proposal: draft,
      generation: _generation,
      serial: serial,
      issued: now,
      expires: expires,
      origin: ThemeFeedbackOrigin.preview,
    );
  }

  Future<ThemeFeedbackDispatchResult> _decision({
    required ThemeFeedbackAction action,
    required ThemeFeedbackCue stock,
    required int generation,
    required int serial,
    required int issued,
    required int expires,
    required ThemeFeedbackOrigin origin,
  }) async {
    if (!ownsAction(action, stock: stock)) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.legacy,
      );
    }
    return _deliver(
      _resolved(action, stock),
      proposal: _session.activeProposal,
      action: action,
      generation: generation,
      serial: serial,
      issued: issued,
      expires: expires,
      origin: origin,
    );
  }

  static bool _hasSound(ThemeFeedbackSound? sound) =>
      sound != null &&
      sound.mode != ThemeFeedbackSoundMode.off &&
      sound.volumePermille != 0;
  static bool _hasHaptic(ThemeFeedbackHaptic? haptic) =>
      haptic != null && haptic.mode != ThemeFeedbackHapticMode.off;

  // Null result means this channel can be sent now.
  ThemeFeedbackChannelResult? _soundGate(
    ThemeFeedbackSound? sound,
    ThemeFeedback? proposal,
    int now,
  ) {
    if (!_hasSound(sound)) return ThemeFeedbackChannelResult.notRequested;
    final p = _session.environment;
    if (!p.soundMasterEnabled ||
        p.ringer != ThemeFeedbackRinger.normal ||
        p.dndClear != true ||
        p.systemSoundEnabled != true ||
        p.audibleSoundVolume != true) {
      return ThemeFeedbackChannelResult.blocked;
    }
    if (p.soundSupported == false) {
      return ThemeFeedbackChannelResult.unsupported;
    }
    if (p.soundSupported != true) return ThemeFeedbackChannelResult.blocked;
    if (sound!.mode == ThemeFeedbackSoundMode.clip &&
        proposal?.clips[sound.sha256] == null) {
      return ThemeFeedbackChannelResult.unready;
    }
    if (_soundInFlight != null || now < _soundNext) {
      return ThemeFeedbackChannelResult.busy;
    }
    return null;
  }

  ThemeFeedbackChannelResult? _hapticGate(
    ThemeFeedbackHaptic? haptic,
    int now,
  ) {
    if (!_hasHaptic(haptic)) return ThemeFeedbackChannelResult.notRequested;
    final p = _session.environment;
    if (!p.hapticMasterEnabled ||
        (p.ringer != ThemeFeedbackRinger.normal &&
            p.ringer != ThemeFeedbackRinger.vibrate) ||
        p.dndClear != true ||
        p.systemHapticEnabled != true) {
      return ThemeFeedbackChannelResult.blocked;
    }
    if (p.hapticSupported == false) {
      return ThemeFeedbackChannelResult.unsupported;
    }
    if (p.hapticSupported != true) return ThemeFeedbackChannelResult.blocked;
    if (_hapticInFlight != null || now < _hapticNext) {
      return ThemeFeedbackChannelResult.busy;
    }
    return null;
  }

  static int _soundHoldMicros(
    ThemeFeedbackSound sound,
    ThemeFeedback? proposal,
  ) {
    final samples = proposal?.clips[sound.sha256]?.sampleCount ?? 0;
    // The model's canonical 24 kHz samples bound custom clip duration.
    final durationMicros = (samples * 1000000 / 24000).ceil();
    return math.max(cooldown.inMicroseconds, durationMicros);
  }

  static int _hapticHoldMicros(ThemeFeedbackHaptic haptic) {
    final patternMicros =
        haptic.pulses.fold<int>(
          0,
          (total, pulse) => total + pulse.durationMs + pulse.gapAfterMs,
        ) *
        1000;
    return math.max(cooldown.inMicroseconds, patternMicros);
  }

  Future<ThemeFeedbackDispatchResult> _deliver(
    ThemeFeedbackCue cue, {
    required ThemeFeedback? proposal,
    ThemeFeedbackAction? action,
    required int generation,
    required int serial,
    required int issued,
    required int expires,
    required ThemeFeedbackOrigin origin,
  }) async {
    if (!_current(generation, expires)) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    final now = clock.nowMicros;
    final blockedSound = _soundGate(cue.sound, proposal, now);
    final blockedHaptic = _hapticGate(cue.haptic, now);
    final sound = blockedSound == null ? cue.sound : null;
    final haptic = blockedHaptic == null ? cue.haptic : null;
    if (sound == null && haptic == null) {
      return ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.accepted,
        output: ThemeFeedbackDriverResult(
          sound: blockedSound!,
          haptic: blockedHaptic!,
        ),
      );
    }
    if (sound != null) {
      _soundInFlight = serial;
      _soundNext = now + _soundHoldMicros(sound, proposal);
    }
    if (haptic != null) {
      _hapticInFlight = serial;
      _hapticNext = now + _hapticHoldMicros(haptic);
    }
    ThemeFeedbackDriverResult native;
    try {
      native = await _driver.play(
        ThemeFeedbackDelivery._(
          generation: generation,
          serial: serial,
          issuedAtMicros: issued,
          expiresAtMicros: expires,
          origin: origin,
          action: action,
          sound: sound,
          haptic: haptic,
        ),
      );
    } catch (_) {
      native = const ThemeFeedbackDriverResult(
        sound: ThemeFeedbackChannelResult.failed,
        haptic: ThemeFeedbackChannelResult.failed,
      );
    } finally {
      if (_soundInFlight == serial) _soundInFlight = null;
      if (_hapticInFlight == serial) _hapticInFlight = null;
    }
    if (!_current(generation, expires)) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.stale,
      );
    }
    ThemeFeedbackChannelResult actual(
      ThemeFeedbackChannelResult? gate,
      ThemeFeedbackChannelResult driver,
    ) =>
        gate ??
        (driver == ThemeFeedbackChannelResult.notRequested
            ? ThemeFeedbackChannelResult.failed
            : driver);
    return ThemeFeedbackDispatchResult(
      ThemeFeedbackDispatchStatus.accepted,
      output: ThemeFeedbackDriverResult(
        sound: actual(blockedSound, native.sound),
        haptic: actual(blockedHaptic, native.haptic),
      ),
    );
  }
}
