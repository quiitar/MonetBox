import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_feedback.dart';
import '../../services/theme_studio/theme_feedback_consent.dart';
import '../../services/theme_studio/theme_feedback_dispatcher.dart';
import '../../services/theme_studio/theme_feedback_platform_driver.dart';
import 'theme_feedback_preview_scope.dart';

/// Trusted root owner: the only place where local approval, lifecycle and the
/// actual top route meet the pure accepted-action dispatcher. A route change,
/// lost foreground, changed grant, or changed draft invalidates old delivery
/// receipts synchronously before any asynchronous platform preparation.
final class ThemeFeedbackRuntime implements ThemeFeedbackPreviewService {
  ThemeFeedbackRuntime({
    required ThemeFeedbackLocalState Function() localState,
    required bool Function() legacyHapticEnabled,
    required bool foreground,
    ThemeFeedbackClock? clock,
  }) : _localState = localState,
       _legacyHapticEnabled = legacyHapticEnabled,
       _foreground = foreground {
    final monotonic = clock ?? StopwatchThemeFeedbackClock();
    _driver = ThemeFeedbackPlatformDriver(clock: monotonic);
    dispatcher = ThemeFeedbackDispatcher(driver: _driver, clock: monotonic);
    navigatorObserver = _FeedbackNavigatorObserver(_topChanged);
  }

  final ThemeFeedbackLocalState Function() _localState;
  final bool Function() _legacyHapticEnabled;
  late final ThemeFeedbackPlatformDriver _driver;
  late final ThemeFeedbackDispatcher dispatcher;
  late final NavigatorObserver navigatorObserver;
  bool _foreground;
  bool _disposed = false;
  Route<dynamic>? _top;
  Object _surfaceToken = Object();
  bool _visible = false;
  ThemeFeedbackLocalState? _lastLocal;
  ThemeFeedbackNativeCapabilities _capabilities =
      const ThemeFeedbackNativeCapabilities();
  Object? _preview;
  Map<String, ThemeFeedbackClip> _previewClips = const {};
  int _prepared = -1;
  int _attempted = -1;
  int _preparing = -1;
  Future<void>? _preparation;
  int _lastCapabilitiesAt = -1000000;
  bool _readingCapabilities = false;

  bool get _eligible => !_disposed && _foreground && _visible && _top != null;
  // Master-only changes are handled by the legacy scope channel split; they
  // never need to load the custom native bank when no proposal is approved.
  bool _usesDriver(ThemeFeedbackLocalState local) =>
      _preview != null || local.approved;

  void _topChanged(Route<dynamic> route) {
    if (_disposed || identical(_top, route)) return;
    _top = route;
    _surfaceToken = Object();
    _visible = true;
    _clearPreview();
    _sync();
  }

  void _clearPreview() {
    _preview = null;
    _previewClips = const {};
  }

  void setForeground(bool value) {
    if (_disposed) return;
    if (_foreground == value) {
      if (!value) return;
      // Startup can expose a null Flutter lifecycle, and a rapid native
      // pause/resume may reach Dart as only the final resumed callback. Treat
      // every real resume as a fresh scope even if our bool already agrees:
      // the native pause floor must never revive the previous generation.
      _surfaceToken = Object();
    }
    _foreground = value;
    if (value) _attempted = -1;
    _clearPreview();
    _capabilities = const ThemeFeedbackNativeCapabilities();
    _lastCapabilitiesAt = -1000000;
    _sync();
  }

  /// Called from notifier/workspace listeners and the real widget acceptance
  /// scope. No await before the UI callback and no event replay after loading.
  void policyChanged() => _sync();

  /// A workspace/native preference replacement invalidates draft auditions
  /// even when the previous workspace never authorized feedback and therefore
  /// both local policy snapshots look identical.
  void sceneChanged() {
    if (_disposed) return;
    _surfaceToken = Object();
    _clearPreview();
    _sync();
  }

  /// A primary tab is a distinct visible surface even though the Flutter
  /// Navigator remains on the same route. A late operation/preview must not
  /// cross that boundary.
  void surfaceChanged(BuildContext context) {
    if (_disposed) return;
    _surfaceToken = Object();
    _clearPreview();
    refresh(context);
  }

  void refresh(BuildContext context) {
    if (_disposed) return;
    final route = ModalRoute.of(context);
    _visible =
        context.mounted &&
        route != null &&
        identical(route, _top) &&
        route.isCurrent;
    if (!_visible) _clearPreview();
    _sync();
  }

  void _sync({bool load = true}) {
    if (_disposed) return;
    final local = _localState();
    if (_lastLocal != null && local != _lastLocal) _clearPreview();
    _lastLocal = local;
    final custom = _usesDriver(local);
    // Legacy app haptics already obey HapticService. Only custom playback
    // additionally combines that setting with the independently local master.
    final hapticEnabled =
        local.hapticEnabled &&
        (!local.approved && _preview == null || _legacyHapticEnabled());
    dispatcher.setSession(
      ThemeFeedbackSession(
        proposal: _preview == null ? local.feedback : null,
        approved: _preview == null && local.approved,
        activationToken: _preview == null ? local.activationToken : null,
        routeToken: _top == null ? null : (_top, _surfaceToken),
        previewToken: _preview,
        environment: _capabilities.environment(
          foreground: _foreground,
          routeVisible: _visible && _top != null,
          soundMasterEnabled: local.soundEnabled,
          hapticMasterEnabled: hapticEnabled,
        ),
      ),
    );
    if (_eligible && custom && load) {
      _requestCapabilities();
      unawaited(_prepareCurrent());
    }
  }

  // Native independently rechecks real OS state on every play. Refreshing a
  // cached capability is nonblocking and cannot replay a blocked old action.
  void _requestCapabilities() {
    final now = dispatcher.clock.nowMicros;
    if (_readingCapabilities || now - _lastCapabilitiesAt < 1000000) return;
    _lastCapabilitiesAt = now;
    _readingCapabilities = true;
    final route = _top;
    final generation = dispatcher.generation;
    unawaited(
      _driver.refreshCapabilities().then((value) {
        _readingCapabilities = false;
        if (!_eligible ||
            !identical(route, _top) ||
            generation != dispatcher.generation) {
          return;
        }
        _capabilities = value;
        _sync();
      }),
    );
  }

  Future<void> _prepareCurrent({bool explicitRetry = false}) {
    final generation = dispatcher.generation;
    if (!_eligible || !_usesDriver(_lastLocal!)) return Future.value();
    if (_prepared == generation) return Future.value();
    if (_preparing == generation && _preparation != null) return _preparation!;
    // Ordinary taps never retry a failed bank load. Only an explicit draft
    // preparation or a genuinely new authorized surface can try again.
    if (_attempted == generation && !explicitRetry) return Future.value();
    _attempted = generation;
    _preparing = generation;
    final clips = _preview == null
        ? _lastLocal!.feedback?.clips ?? const <String, ThemeFeedbackClip>{}
        : _previewClips;
    final future = _driver
        .prepare(generation, clips, preloadSounds: _lastLocal!.soundEnabled)
        .then((value) {
          if (!_eligible || dispatcher.generation != generation) return;
          _preparing = -1;
          _preparation = null;
          if (value == null) return;
          _prepared = generation;
          // A prepare handshake may provide the first real capability snapshot.
          // Only a changed policy causes a new generation and another preparation.
          _capabilities = value;
          _sync();
        });
    _preparation = future;
    return future;
  }

  bool _sameClips(Map<String, ThemeFeedbackClip> clips) =>
      _previewClips.length == clips.length &&
      _previewClips.entries.every((e) => clips[e.key] == e.value);

  @override
  Future<void> prepare({required Map<String, ThemeFeedbackClip> clips}) async {
    if (!_eligible) return;
    if (_preview == null || !_sameClips(clips)) {
      _preview = Object();
      _previewClips = Map.unmodifiable(clips);
    }
    _sync(load: false);
    if (_preview == null) return;
    final token = _preview;
    final generation = dispatcher.generation;
    await _prepareCurrent(explicitRetry: true);
    // Capability establishment may advance the first preparation epoch.
    if (token == _preview &&
        _preview != null &&
        _eligible &&
        generation != dispatcher.generation) {
      await _prepareCurrent();
    }
  }

  static const _stale = ThemeFeedbackDispatchResult(
    ThemeFeedbackDispatchStatus.stale,
  );

  @override
  Future<ThemeFeedbackDispatchResult> audition({
    required ThemeFeedbackCue cue,
    required Map<String, ThemeFeedbackClip> clips,
  }) async {
    if (!_eligible) return _stale;
    // Explicit user audition can request preparation, but no late sound may
    // escape the accepted tap's deadline, route, draft or local policy.
    final deadline =
        dispatcher.clock.nowMicros +
        ThemeFeedbackDispatcher.activationBudget.inMicroseconds;
    final route = _top;
    final pending = prepare(clips: clips);
    final token = _preview;
    final remaining = deadline - dispatcher.clock.nowMicros;
    if (remaining <= 0) return _stale;
    var timedOut = false;
    await pending.timeout(
      Duration(microseconds: remaining),
      onTimeout: () {
        timedOut = true;
      },
    );
    if (timedOut ||
        !_eligible ||
        token == null ||
        token != _preview ||
        !identical(route, _top) ||
        dispatcher.clock.nowMicros > deadline) {
      return _stale;
    }
    ThemeFeedback draft;
    try {
      draft = ThemeFeedback(defaults: cue, clips: clips);
    } catch (_) {
      return const ThemeFeedbackDispatchResult(
        ThemeFeedbackDispatchStatus.rejected,
      );
    }
    return dispatcher.audition(
      previewToken: token,
      cue: cue,
      draft: draft,
      deadlineMicros: deadline,
    );
  }

  @override
  void stop() {
    if (_disposed || _preview == null) return;
    _clearPreview();
    _sync();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _clearPreview();
    dispatcher.dispose();
  }
}

final class _FeedbackNavigatorObserver extends NavigatorObserver {
  _FeedbackNavigatorObserver(this.changed);
  final void Function(Route<dynamic>) changed;
  @override
  void didChangeTop(
    Route<dynamic> topRoute,
    Route<dynamic>? previousTopRoute,
  ) => changed(topRoute);
}
