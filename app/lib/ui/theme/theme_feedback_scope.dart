import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart'
    show LongPressSemanticsEvent, TapSemanticEvent;

import '../../models/theme_feedback.dart';
import '../../services/theme_studio/theme_feedback_dispatcher.dart';

/// The actual owner supplies its stock behavior, not a heuristic inferred
/// from the visible caption or the registry's descriptive default.
abstract final class ThemeFeedbackStockCues {
  static const silent = ThemeFeedbackCue(
    sound: ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.off(),
  );
  static ThemeFeedbackCue get materialTap => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.fuchsia => const ThemeFeedbackCue(
      sound: ThemeFeedbackSound.system(),
      haptic: ThemeFeedbackHaptic.off(),
    ),
    _ => silent,
  };
  static ThemeFeedbackCue get materialLongPress =>
      switch (defaultTargetPlatform) {
        TargetPlatform.android ||
        TargetPlatform.fuchsia => const ThemeFeedbackCue(
          sound: ThemeFeedbackSound.off(),
          haptic: ThemeFeedbackHaptic.system(),
        ),
        TargetPlatform.iOS => ThemeFeedbackCue(
          sound: const ThemeFeedbackSound.system(),
          haptic: ThemeFeedbackHaptic.preset(
            ThemeFeedbackHapticPreset.heavyImpact,
          ),
        ),
        _ => silent,
      };
  static final selection = ThemeFeedbackCue(
    sound: const ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.selection),
  );
  static ThemeFeedbackCue get selectionWithClick =>
      ThemeFeedbackCue(sound: materialTap.sound, haptic: selection.haptic);
  static final mediumImpact = ThemeFeedbackCue(
    sound: const ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.mediumImpact),
  );
  static final lightImpact = ThemeFeedbackCue(
    sound: const ThemeFeedbackSound.off(),
    haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.lightImpact),
  );
}

final class ThemeFeedbackBinding {
  const ThemeFeedbackBinding({
    required this.owned,
    this.dispatcher,
    this.receipt,
  });

  /// True even if the override is silent or safely blocked. The owner
  /// skips overlapping stock app feedback, not its action. On an inherited
  /// mixed stock cue this specifically suppresses the manually owned
  /// haptic axis when muted; the framework cue is restored separately.
  final bool owned;
  final ThemeFeedbackDispatcher? dispatcher;
  final ThemeFeedbackActivation? receipt;
}

/// A known, app-owned presentation surface. It supplies a stable category
/// fallback for otherwise untyped shared controls, never guesses from route
/// names, translated captions, or arbitrary data.
class ThemeFeedbackRoleScope extends InheritedWidget {
  const ThemeFeedbackRoleScope({
    super.key,
    required this.group,
    required super.child,
  });
  final ThemeFeedbackGroup group;

  static ThemeFeedbackAction actionOf(
    BuildContext context, {
    required ThemeFeedbackAction fallback,
  }) =>
      context
          .getInheritedWidgetOfExactType<ThemeFeedbackRoleScope>()
          ?.group
          .genericAction ??
      fallback;

  @override
  bool updateShouldNotify(ThemeFeedbackRoleScope oldWidget) =>
      group != oldWidget.group;
}

/// Inherited, opt-in adapter from real accepted widget callbacks to the pure
/// dispatcher. The root refresh callback reads the active local consent,
/// actual route and lifecycle synchronously at the point of input. No side
/// effects on a build, pointer down, visual animation or focus change.
class ThemeFeedbackScope extends InheritedWidget {
  const ThemeFeedbackScope({
    super.key,
    required ThemeFeedbackDispatcher this.dispatcher,
    required void Function(BuildContext) this.refresh,
    this.surfaceChanged,
    required super.child,
  }) : silent = false;

  /// A safe visual specimen is deliberately not another production input
  /// route. Users audition a chosen cue through its separate Play control.
  const ThemeFeedbackScope.silent({super.key, required super.child})
    : dispatcher = null,
      refresh = null,
      surfaceChanged = null,
      silent = true;

  final ThemeFeedbackDispatcher? dispatcher;
  final void Function(BuildContext context)? refresh;
  final void Function(BuildContext context)? surfaceChanged;
  final bool silent;

  /// A primary tab may change while retaining the same ModalRoute. Drop
  /// old receipts and preview/prepared output before any later action.
  /// The root owner publishes a new trusted surface token and prepares
  /// its native scope; absent a root callback the dispatcher fails closed.
  static void routeSurfaceChanged(BuildContext context) {
    if (!context.mounted) return;
    final scope = maybeOf(context);
    if (scope == null || scope.silent) return;
    final callback = scope.surfaceChanged;
    if (callback == null) {
      scope.dispatcher?.cancelPending();
      return;
    }
    try {
      callback(context);
    } catch (_) {
      scope.dispatcher?.cancelPending();
    }
  }

  static ThemeFeedbackScope? maybeOf(
    BuildContext context, {
    bool listen = false,
  }) => listen
      ? context.dependOnInheritedWidgetOfExactType<ThemeFeedbackScope>()
      : context.getInheritedWidgetOfExactType<ThemeFeedbackScope>();

  /// Only to determine whether an overlapping legacy raw/tactile action must
  /// be suppressed. Never creates a receipt or plays an effect.
  static bool ownsCurrent(
    BuildContext context,
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
  }) {
    if (!context.mounted) return true;
    final scope = maybeOf(context);
    if (scope == null) return false;
    if (scope.silent) return true;
    try {
      scope.refresh!(context);
      final dispatcher = scope.dispatcher!;
      if (dispatcher.isDisposed || !dispatcher.session.visible) return true;
      if (!dispatcher.hasCustomOverride(action, stock: stock)) {
        return _legacyOwned(stock, dispatcher.session.environment);
      }
      return true;
    } catch (_) {
      // Policy refresh is a trusted dependency; unavailable means no
      // feedback rather than bypassing an unknown local mute preference.
      scope.dispatcher?.cancelPending();
      return true;
    }
  }

  /// Call only after the actual owner's enabled/accepted guards. The scope
  /// does not intercept navigation, VPN, application callbacks or gestures.
  /// If the owner opted out of the framework click when this scope is
  /// present, the two legacyMaterial flags restore exactly the appropriate
  /// platform stock cue only when the dispatcher declined ownership.
  static ThemeFeedbackBinding recordAccepted(
    BuildContext context,
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
    bool accepted = true,
    bool enabled = true,
    bool legacyMaterialTap = false,
    bool legacyMaterialLongPress = false,
  }) {
    if (!accepted ||
        !enabled ||
        !context.mounted ||
        action.requiresUserInitiatedCompletion) {
      return const ThemeFeedbackBinding(owned: true);
    }
    final scope = maybeOf(context);
    if (scope == null) return const ThemeFeedbackBinding(owned: false);
    if (scope.silent) {
      _announce(
        context,
        tap: legacyMaterialTap,
        longPress: legacyMaterialLongPress,
      );
      return const ThemeFeedbackBinding(owned: true);
    }
    final dispatcher = scope.dispatcher!;
    try {
      scope.refresh!(context);
      // A stale/offstage callback must not fall through to a platform
      // click just because no portable profile currently owns it.
      if (dispatcher.isDisposed || !dispatcher.session.visible) {
        return const ThemeFeedbackBinding(owned: true);
      }
      if (!dispatcher.hasCustomOverride(action, stock: stock)) {
        // Preserve the actual owner's ordinary system behavior. In
        // particular a local vibration mute must not replace an otherwise
        // allowed platform click with a custom-driver request, and vice
        // versa. No prepared bank or cached OS capability is needed for
        // unchanged stock framework feedback.
        final environment = dispatcher.session.environment;
        final receipt = dispatcher.acceptLegacy(action, stock: stock);
        _restoreLegacy(
          context,
          environment,
          tap: legacyMaterialTap,
          longPress: legacyMaterialLongPress,
        );
        return ThemeFeedbackBinding(
          owned: _legacyOwned(stock, environment),
          dispatcher: dispatcher,
          receipt: receipt,
        );
      }
      final receipt = dispatcher.accept(action, stock: stock);
      _announce(
        context,
        tap: legacyMaterialTap,
        longPress: legacyMaterialLongPress,
      );
      return ThemeFeedbackBinding(
        owned: true,
        dispatcher: dispatcher,
        receipt: receipt,
      );
    } catch (_) {
      dispatcher.cancelPending();
      _announce(
        context,
        tap: legacyMaterialTap,
        longPress: legacyMaterialLongPress,
      );
      return const ThemeFeedbackBinding(owned: true);
    }
  }

  static bool _legacyOwned(
    ThemeFeedbackCue stock,
    ThemeFeedbackEnvironment environment,
  ) {
    final hasHaptic =
        stock.haptic != null &&
        stock.haptic!.mode != ThemeFeedbackHapticMode.off;
    final hasSound =
        stock.sound != null &&
        stock.sound!.mode != ThemeFeedbackSoundMode.off &&
        stock.sound!.volumePermille != 0;
    // Manual owners already funnel stock haptics through HapticService.
    // The scoped framework click is independently restored or masked here.
    return hasHaptic
        ? !environment.hapticMasterEnabled
        : hasSound && !environment.soundMasterEnabled;
  }

  static void _restoreLegacy(
    BuildContext context,
    ThemeFeedbackEnvironment environment, {
    required bool tap,
    required bool longPress,
  }) {
    if (tap) {
      if (environment.soundMasterEnabled) {
        _legacyFeedback(() => Feedback.forTap(context));
      } else {
        _announce(context, tap: true, longPress: false);
      }
    }
    if (!longPress) return;
    if (environment.soundMasterEnabled && environment.hapticMasterEnabled) {
      _legacyFeedback(() => Feedback.forLongPress(context));
      return;
    }
    _announce(context, tap: false, longPress: true);
    // Flutter's stock long press has both axes on iOS, haptic-only on
    // Android/Fuchsia and no physical effect on desktop. Keep the allowed
    // part without calling the combined Feedback API a second time.
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
        if (environment.hapticMasterEnabled) {
          _legacyFeedback(HapticFeedback.vibrate);
        }
      case TargetPlatform.iOS:
        if (environment.soundMasterEnabled) {
          _legacyFeedback(() => SystemSound.play(SystemSoundType.click));
        }
        if (environment.hapticMasterEnabled) {
          _legacyFeedback(HapticFeedback.heavyImpact);
        }
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        break;
    }
  }

  // Feedback.forTap normally combines an accessibility semantic event with
  // a platform click. Replacing the latter must not silence the former.
  static void _announce(
    BuildContext context, {
    required bool tap,
    required bool longPress,
  }) {
    try {
      final target = context.findRenderObject();
      if (tap) target?.sendSemanticsEvent(const TapSemanticEvent());
      if (longPress) {
        target?.sendSemanticsEvent(const LongPressSemanticsEvent());
      }
    } catch (_) {
      // Platform accessibility remains authoritative.
    }
  }

  static void _legacyFeedback(Future<void> Function() effect) {
    try {
      unawaited(effect().catchError((Object _) {}));
    } catch (_) {
      // Interaction feedback can never block the actual action.
    }
  }

  @override
  bool updateShouldNotify(ThemeFeedbackScope oldWidget) =>
      dispatcher != oldWidget.dispatcher ||
      refresh != oldWidget.refresh ||
      surfaceChanged != oldWidget.surfaceChanged ||
      silent != oldWidget.silent;
}
