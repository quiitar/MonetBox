import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../models/theme_appearance.dart';
import '../../../models/home_design.dart';
import '../../../ui/theme/client_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../ui/theme/theme_labels.dart';
import 'signal_hero_geometry.dart';

/// The hero form is distinct; all its timings use the shared motion tokens.
abstract final class _VpnMotion {
  static const pressedScale = .94;
  static const lobes = 8;
  static const maxConfirmationScale = 1.035;

  /// Original orbit-latch choreography: the contour turns, not the mark or
  /// hitbox. Spatial angular movement carries velocity across reversals.
  static final orbitSpring = SpringDescription.withDurationAndBounce(
    duration: ExpressiveMotion.spatial,
    bounce: 0,
  );
}

enum _HeroStage { idle, starting, connected, stopping }

typedef _ShapeMix = ({double triangle, double flower, double square});
typedef _TonePair = ({Color background, Color ink});
typedef _OrbitSignal = ({double phase, double sweep, double opacity});
typedef _ContourSpec = ({
  ThemeHero? idleOverride,
  ThemeHero variant,
  ThemeHero connected,
  int lobes,
  int amplitudePermille,
});
const _defaultContour = (
  idleOverride: null as ThemeHero?,
  variant: ThemeHero.cookie,
  connected: ThemeHero.cookie,
  lobes: _VpnMotion.lobes,
  amplitudePermille: 55,
);

_ShapeMix _poseFor(_HeroStage stage) => (
  triangle: stage == _HeroStage.starting ? 1.0 : 0.0,
  flower: stage == _HeroStage.connected ? 1.0 : 0.0,
  square: stage == _HeroStage.stopping ? 1.0 : 0.0,
);

_ShapeMix _mixPoses(_ShapeMix a, _ShapeMix b, double t) => (
  triangle: a.triangle + (b.triangle - a.triangle) * t,
  flower: a.flower + (b.flower - a.flower) * t,
  square: a.square + (b.square - a.square) * t,
);

class ExpressiveVpnButton extends StatefulWidget {
  const ExpressiveVpnButton({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.transitioning,
    required this.onPressed,
    this.disconnecting = false,
    this.size = 180,
    this.signal = false,
    this.aliasId,
    this.actionIdentity,
    this.ownsAcceptedFeedback,
    this.onAcceptedTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final bool transitioning;
  final bool disconnecting;

  /// The contour footprint, independent of its full-scale action caption.
  final double size;

  /// Only the opt-in Signal home uses a wide, breathing geometry.
  final bool signal;
  final VoidCallback? onPressed;
  final ThemeLabelId? aliasId;

  /// Identity of the actual rendered action, independent of its caption.
  /// A pointer started on Connect cannot turn into Disconnect on release.
  final ThemeFeedbackAction? actionIdentity;

  /// The current local dispatcher owns this action, including explicit off.
  /// Query at pointer-down; this is only an ownership decision, not a cue.
  final bool Function()? ownsAcceptedFeedback;

  /// The screen revalidates the live action before taking it. Report whether
  /// this same gesture already attempted the old pointer-down haptic, so an
  /// approval change during the gesture cannot produce a second effect.
  final ValueChanged<bool>? onAcceptedTap;

  @override
  State<ExpressiveVpnButton> createState() => _ExpressiveVpnButtonState();
}

class _ExpressiveVpnButtonState extends State<ExpressiveVpnButton>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late _HeroStage _targetStage = _stageFor(widget);
  late _ShapeMix _from = _poseFor(_targetStage);
  late final AnimationController _shape = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _turn = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _seal = AnimationController(
    vsync: this,
    duration: ExpressiveMotion.spatial,
    value: 1,
  );
  double _sealOrigin = -.25;
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _activity = AnimationController(
    vsync: this,
    duration: ExpressiveMotion.activity,
  );
  late final AnimationController _confirmation = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _tone = AnimationController(
    vsync: this,
    value: 1,
    duration: ExpressiveMotion.effects,
  );
  _TonePair? _toneFrom;
  _TonePair? _toneTarget;
  late final Listenable _motion = Listenable.merge([
    _shape,
    _turn,
    _seal,
    _press,
    _activity,
    _confirmation,
    _tone,
  ]);
  final _signalCanvas = GlobalKey();
  // Created only when Signal is selected. The default hero retains its
  // original finite choreography and schedules no ambient frames.
  AnimationController? _signalBreath;
  ScrollPosition? _signalScroll;
  bool _signalVisible = true;
  bool _signalMeasurementPending = false;
  bool? _motionAllowed;
  bool? _pressAllowed;
  _ContourSpec _contour = _defaultContour;
  List<_HeroPoint> _points = _HeroOutline.stockPoints;
  ThemeMotion? _motionMode;
  ThemeMotionCustomization? _heroMotion;
  ThemeMotionCustomization? _pressMotion;

  double get _energy =>
      ExpressiveMotion.intensity(context, ThemeMotionGroup.hero);
  bool get _decorative =>
      ExpressiveMotion.decorative(context, group: ThemeMotionGroup.hero);
  bool _localConnectRequested = false;
  late bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _pressed = false;
  int? _pointer;
  ThemeFeedbackAction? _gestureAction;
  bool _gesturePending = false;
  bool _gestureCancelled = false;
  bool _legacyPressAttempted = false;
  Offset? _pointerOrigin;

  _HeroStage _stageFor(ExpressiveVpnButton button) {
    if (button.transitioning && button.disconnecting) {
      return _HeroStage.stopping;
    }
    if (button.active) return _HeroStage.connected;
    return button.transitioning ? _HeroStage.starting : _HeroStage.idle;
  }

  bool get _connecting => _stageFor(widget) == _HeroStage.starting;

  bool get _canAnimate => _motionAllowed ?? false;

  _ShapeMix get _currentMix =>
      _mixPoses(_from, _poseFor(_targetStage), _shape.value.clamp(0.0, 1.0));

  /// Rest orientations respect each contour's rotational symmetry. Theme
  /// shape variants can supply their own symmetry here without changing the
  /// native state, stationary brand mark or fixed action surface.
  double _restPeriod(_HeroStage stage) => switch (stage) {
    _HeroStage.starting => 1 / 3,
    _HeroStage.connected =>
      _contour.connected == ThemeHero.cookie ? 1 / _contour.lobes : 1 / 4,
    _HeroStage.idle =>
      _contour.idleOverride == ThemeHero.cookie ? 1 / _contour.lobes : 1 / 4,
    _HeroStage.stopping => 1 / 4,
  };

  void _retargetTurn(
    _HeroStage previous,
    _HeroStage next, {
    required bool snap,
  }) {
    if (snap || _energy == 0 || widget.signal) {
      _turn.value = 0;
      return;
    }
    if (previous == next) return;
    final position = _turn.value;
    final period = _restPeriod(next);
    final lattice = position / period;
    // The opening contour travels clockwise; release travels the other
    // direction. A confirmed state latches to the nearest equivalent pose.
    // The symmetry guarantees identical still frames after the turn.
    final double target = switch (next) {
      _HeroStage.starting => ((lattice + .0001).floor() + 1) * period,
      _HeroStage.stopping => ((lattice - .0001).ceil() - 1) * period,
      _HeroStage.connected => lattice.round() * period,
      _HeroStage.idle =>
        previous == _HeroStage.stopping &&
                (lattice - lattice.round()).abs() < .001
            ? (lattice.round() - 1) * period
            : lattice.round() * period,
    };
    ExpressiveMotion.move(
      _turn,
      target,
      reduceMotion: false,
      motionContext: context,
      group: ThemeMotionGroup.hero,
      profile: _VpnMotion.orbitSpring,
    );
  }

  void _retarget(_HeroStage next, {required bool snap}) {
    final previousStage = _targetStage;
    final current = _currentMix;
    final previous = _poseFor(_targetStage);
    // Project the contour's actual velocity onto the new direction. There is
    // no intermediate "success" waypoint to visit after a cancellation.
    final velocity = _shape.velocity;
    final target = _poseFor(next);
    final dt = target.triangle - current.triangle;
    final df = target.flower - current.flower;
    final ds = target.square - current.square;
    final lengthSquared = dt * dt + df * df + ds * ds;
    final projected = lengthSquared > .000001
        ? ((previous.triangle - _from.triangle) * dt +
                  (previous.flower - _from.flower) * df +
                  (previous.square - _from.square) * ds) *
              velocity /
              lengthSquared
        : 0.0;
    _from = current;
    _targetStage = next;
    _retargetTurn(previousStage, next, snap: snap);
    if (snap || lengthSquared <= .000001) {
      _shape.value = 1;
      return;
    }
    _shape.value = 0;
    ExpressiveMotion.move(
      _shape,
      1,
      reduceMotion: false,
      motionContext: context,
      group: ThemeMotionGroup.hero,
      profile: ExpressiveMotion.outlineSpring,
      velocityImpulse: projected.clamp(-8.0, 8.0),
    );
  }

  _TonePair _targetTones(ColorScheme cs) {
    final connected = _stageFor(widget) == _HeroStage.connected;
    final enabled = widget.onPressed != null || widget.transitioning;
    final background = connected
        ? cs.primary
        : _connecting
        ? cs.primaryContainer
        : enabled
        ? cs.secondaryContainer
        : cs.surfaceContainerHigh;
    final preferred = connected
        ? cs.onPrimary
        : _connecting
        ? cs.onPrimaryContainer
        : enabled
        ? cs.onSecondaryContainer
        : cs.onSurfaceVariant;
    // A user palette can be unusually low-chroma. Keep theme colors whenever
    // they meet contrast and fall back only for accessibility.
    for (final ink in [preferred, cs.onSurface, cs.inverseSurface]) {
      if (ExpressiveMotion.contrastRatio(background, ink) >= 4.5) {
        return (background: background, ink: ink);
      }
    }
    final ink = ExpressiveMotion.contrastRatio(background, Colors.white) >= 4.5
        ? Colors.white
        : Colors.black;
    return (background: background, ink: ink);
  }

  _TonePair get _currentTones {
    final target = _toneTarget!;
    final begin = _toneFrom!;
    final t = ExpressiveMotion.effectsCurve.transform(_tone.value);
    final background = Color.lerp(begin.background, target.background, t)!;
    final ink = Color.lerp(begin.ink, target.ink, t)!;
    // Enforce the threshold on actual painted frames, not only samples.
    if (ExpressiveMotion.contrastRatio(background, ink) < 4.5) return target;
    return (background: background, ink: ink);
  }

  void _syncTones({required bool snap}) {
    final next = _targetTones(Theme.of(context).colorScheme);
    if (_toneTarget == next && !snap) return;
    final current = _toneTarget == null ? next : _currentTones;
    _toneFrom = current;
    _toneTarget = next;
    if (snap ||
        current == next ||
        !ExpressiveMotion.canBlendTones(
          current.background,
          current.ink,
          next.background,
          next.ink,
        )) {
      _tone.value = 1;
    } else {
      _tone.forward(from: 0);
    }
  }

  /// A small signal travels one circuit while work is pending. It is
  /// decorative, finite and never encodes a percentage or completion time.
  /// On confirmed local success the sweep closes and dissolves as the
  /// original M terminals close. A cancelled/failed operation cannot seal.
  _OrbitSignal? get _visibleSignal {
    if (!_canAnimate || !_decorative) return null;
    if (_targetStage == _HeroStage.starting ||
        _targetStage == _HeroStage.stopping) {
      final t = _activity.value;
      final alpha =
          .62 * _energy * math.pow(math.sin(math.pi * t), 2).toDouble();
      if (alpha < .001) return null;
      final direction = _targetStage == _HeroStage.starting ? 1.0 : -1.0;
      return (
        phase: -.25 + direction * t,
        sweep: direction * (.19 + .12 * math.sin(math.pi * t)),
        opacity: alpha,
      );
    }
    if (_targetStage == _HeroStage.connected && _seal.isAnimating) {
      final t = ExpressiveMotion.effectsCurve.transform(_seal.value);
      return (
        phase: _sealOrigin,
        sweep: .30 + .68 * t,
        opacity: .58 * _energy * (1 - _seal.value),
      );
    }
    return null;
  }

  void _parkPress() {
    _pointer = null;
    _pointerOrigin = null;
    _pressed = false;
    _press.value = 1;
  }

  void _park() {
    _localConnectRequested = false;
    _retarget(_stageFor(widget), snap: true);
    _confirmation.value = 1;
    _activity.value = 1;
    _seal.value = 1;
    _syncTones(snap: true);
  }

  void _syncVisibility() {
    final visible =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false &&
        (!widget.signal || _signalVisible);
    final pressAllowed =
        visible &&
        !ExpressiveMotion.reduce(context, group: ThemeMotionGroup.press);
    if (_pressAllowed != pressAllowed) {
      _pressAllowed = pressAllowed;
      if (!pressAllowed) _parkPress();
    }
    final allowed =
        visible &&
        !ExpressiveMotion.reduce(context, group: ThemeMotionGroup.hero);
    if (_motionAllowed != allowed) {
      _motionAllowed = allowed;
      if (!allowed) _park();
      // Revealing a running operation never replays its confirmation.
    }
    _syncSignalBreathing();
  }

  /// Ambient motion is scoped to the visible action, not the Home page.
  /// Scroll position changes schedule a single post-layout intersection
  /// check. Each animation tick itself does no layout or visibility work.
  void _scheduleSignalMeasurement() {
    if (!widget.signal || _signalMeasurementPending) return;
    _signalMeasurementPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _signalMeasurementPending = false;
      if (!mounted || !widget.signal) return;
      final render = _signalCanvas.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) return;
      final viewport = RenderAbstractViewport.maybeOf(render);
      final visible =
          viewport == null ||
          MatrixUtils.transformRect(
            render.getTransformTo(viewport),
            render.paintBounds,
          ).overlaps(viewport.paintBounds);
      if (visible != _signalVisible) {
        _signalVisible = visible;
        _syncVisibility();
      }
    });
  }

  void _listenSignalScroll() {
    final position = widget.signal
        ? Scrollable.maybeOf(context)?.position
        : null;
    if (!identical(_signalScroll, position)) {
      _signalScroll?.removeListener(_scheduleSignalMeasurement);
      _signalScroll = position;
      _signalScroll?.addListener(_scheduleSignalMeasurement);
    }
    _scheduleSignalMeasurement();
  }

  void _syncSignalBreathing() {
    if (!widget.signal) {
      _signalBreath?.stop();
      return;
    }
    final controller = _signalBreath ??= AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
    final enabled =
        _canAnimate &&
        _decorative &&
        (widget.onPressed != null || widget.transitioning);
    if (enabled && !controller.isAnimating) {
      controller.repeat();
    } else if (!enabled && controller.isAnimating) {
      // Preserve the parked phase across tab/route/scroll changes. A
      // reduced-motion profile suppresses the phase amplitude altogether.
      controller.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tokens = ExpressiveThemeExtension.of(context);
    final custom = tokens.component(ThemeComponentId.hero);
    final _ContourSpec spec = (
      idleOverride: custom?.idleShape,
      variant: tokens.appearance.hero,
      connected: custom?.connectedShape ?? tokens.appearance.hero,
      lobes: custom?.cookieLobes ?? _VpnMotion.lobes,
      amplitudePermille: custom?.cookieAmplitudePermille ?? 55,
    );
    if (spec != _contour) {
      _contour = spec;
      _points = spec == _defaultContour
          ? _HeroOutline.stockPoints
          : _HeroOutline.samplesFor(spec);
      _turn.value =
          0; // A profile change installs one whole contour atomically.
    }
    _syncVisibility();
    final mode = ExpressiveMotion.modeOf(context);
    final heroMotion = tokens.motion(ThemeMotionGroup.hero);
    final pressMotion = tokens.motion(ThemeMotionGroup.press);
    if (_motionMode != mode || _heroMotion != heroMotion) {
      final retarget = _motionMode != null;
      _motionMode = mode;
      _heroMotion = heroMotion;
      _tone.duration = ExpressiveMotion.duration(
        context,
        ExpressiveMotion.effects,
        group: ThemeMotionGroup.hero,
      );
      _seal.duration = ExpressiveMotion.duration(
        context,
        ExpressiveMotion.spatial,
        group: ThemeMotionGroup.hero,
      );
      if (!_decorative) {
        _activity.value = 1;
        _seal.value = 1;
        _confirmation.value = 1;
      }
      if (retarget && _canAnimate) {
        if (_shape.isAnimating) _retarget(_targetStage, snap: false);
        if (_energy == 0) _turn.value = 0;
      }
    }
    if (_pressMotion != pressMotion) {
      _pressMotion = pressMotion;
      if (_pressAllowed == true && _press.isAnimating) _movePress();
    }
    _syncTones(snap: !_canAnimate);
    _listenSignalScroll();
    _syncSignalBreathing();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncVisibility();
  }

  @override
  void didUpdateWidget(ExpressiveVpnButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signal != widget.signal) {
      _signalVisible = true;
      _listenSignalScroll();
      _syncVisibility();
    } else if (widget.signal) {
      _scheduleSignalMeasurement();
    }
    if (_gesturePending &&
        (oldWidget.actionIdentity != widget.actionIdentity ||
            widget.onPressed == null)) {
      _gestureCancelled = true;
      _pointer = null;
      _pointerOrigin = null;
      _setPressed(false);
    }
    final previous = _stageFor(oldWidget);
    final next = _stageFor(widget);
    if (_targetStage != next) {
      // Capture the outgoing orbit phase before changing the truthful state.
      _sealOrigin = previous == _HeroStage.starting && _activity.isAnimating
          ? -.25 + _activity.value
          : -.25;
      _retarget(next, snap: !_canAnimate);
      _seal.value = 1;
      if (_canAnimate &&
          _decorative &&
          !widget.signal &&
          (next == _HeroStage.starting || next == _HeroStage.stopping)) {
        _activity.duration = ExpressiveMotion.duration(
          context,
          next == _HeroStage.starting
              ? ExpressiveMotion.activity
              : ExpressiveMotion.spatial,
          group: ThemeMotionGroup.hero,
        );
        _activity.forward(from: 0);
      } else {
        // Completion and reversal never retain an old working signal.
        _activity.value = 1;
      }
    }

    if (next == _HeroStage.connected && !oldWidget.active) {
      if (_localConnectRequested && _canAnimate && _decorative) {
        if (!widget.signal) _seal.forward(from: 0);
        ExpressiveMotion.move(
          _confirmation,
          1,
          reduceMotion: false,
          motionContext: context,
          group: ThemeMotionGroup.hero,
          profile: ExpressiveMotion.quickSpring,
          velocityImpulse: .9,
        );
      }
      _localConnectRequested = false;
    } else if (next == _HeroStage.idle || next == _HeroStage.stopping) {
      if (_stageFor(oldWidget) != next) _localConnectRequested = false;
    }
    if (widget.onPressed == null && _pressed) {
      _pointer = null;
      _pointerOrigin = null;
      _setPressed(false);
    }
    _syncTones(snap: !_canAnimate);
    _syncSignalBreathing();
  }

  void _handleTap() {
    final action = widget.onPressed;
    final staleGesture =
        _gesturePending &&
        (_gestureCancelled || _gestureAction != widget.actionIdentity);
    final legacyPressAttempted = _gesturePending && _legacyPressAttempted;
    _clearGestureFeedback();
    if (action == null || staleGesture) return;
    if (_stageFor(widget) == _HeroStage.idle && _canAnimate) {
      _localConnectRequested = true;
      // Home publishes "preparing" synchronously when it accepts a start. If
      // this was instead Add Server, disabled by a guard, or simply no-op,
      // don't attribute an unrelated external connection to this old tap.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stageFor(widget) == _HeroStage.idle) {
          _localConnectRequested = false;
        }
      });
    } else {
      // A supported cancellation/disconnect is a new local intention.
      _localConnectRequested = false;
    }
    final accepted = widget.onAcceptedTap;
    if (accepted == null) {
      action();
    } else {
      accepted(legacyPressAttempted);
    }
  }

  void _clearGestureFeedback() {
    _gesturePending = false;
    _gestureCancelled = false;
    _gestureAction = null;
    _legacyPressAttempted = false;
  }

  void _pointerDown(PointerDownEvent event) {
    if (widget.onPressed == null ||
        _pointer != null ||
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    _pointer = event.pointer;
    _pointerOrigin = event.position;
    _clearGestureFeedback();
    _gesturePending = true;
    _gestureAction = widget.actionIdentity;
    _setPressed(true);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (_pointer == event.pointer &&
        (event.position - _pointerOrigin!).distance > kTouchSlop) {
      _gestureCancelled = true;
      _pointerEnd(event);
    }
  }

  void _pointerEnd(PointerEvent event) {
    if (_pointer != event.pointer) return;
    if (event is PointerCancelEvent) _gestureCancelled = true;
    _pointer = null;
    _pointerOrigin = null;
    _setPressed(false);
  }

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressed = pressed;
    if (pressed &&
        ThemeFeedbackScope.maybeOf(context)?.silent != true &&
        !(widget.ownsAcceptedFeedback?.call() ?? false)) {
      _legacyPressAttempted = true;
      HapticService.I.onVpnHeroPress();
    }
    _movePress();
  }

  void _movePress() {
    final intensity = ExpressiveMotion.intensity(
      context,
      ThemeMotionGroup.press,
    );
    ExpressiveMotion.move(
      _press,
      _pressed ? 1 - (1 - _VpnMotion.pressedScale) * intensity : 1,
      reduceMotion: _pressAllowed != true,
      motionContext: context,
      group: ThemeMotionGroup.press,
      profile: _pressed
          ? ExpressiveMotion.pressDownSpring
          : ExpressiveMotion.pressSpring,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _signalScroll?.removeListener(_scheduleSignalMeasurement);
    _signalBreath?.dispose();
    _tone.dispose();
    _shape.dispose();
    _turn.dispose();
    _seal.dispose();
    _press.dispose();
    _activity.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  bool get _usesMark =>
      widget.icon == Icons.power_settings_new ||
      widget.icon == Icons.power_settings_new_rounded ||
      widget.icon == Icons.verified_user_outlined ||
      widget.icon == Icons.shield ||
      widget.icon == Icons.shield_outlined;

  @override
  Widget build(BuildContext context) {
    if (widget.signal) return _buildSignal(context);
    final design = ClientDesign.of(context);
    if (!design.isLegacy) return _buildClientAction(context, design);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final captionStyle = (theme.textTheme.titleSmall ?? const TextStyle())
        .copyWith(
          color: widget.onPressed != null || widget.transitioning
              ? colors.onSurface
              : colors.onSurfaceVariant,
          fontWeight: style.weight(FontWeight.w600),
        );
    final id = !widget.transitioning ? widget.aliasId : null;
    final accessibleLabel = id == null
        ? Text(widget.label, textAlign: TextAlign.center, style: captionStyle)
        : ThemeActionLabel(
            canonical: widget.label,
            id: id,
            style: captionStyle,
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final dimension = constraints.hasBoundedWidth
            ? math.min(widget.size, constraints.maxWidth)
            : widget.size;
        // The action caption is a separate typographic plane. Give it a
        // stable budget independent of the current label, without enlarging
        // the contour or reducing the user's system font scale.
        final captionReserve = MediaQuery.textScalerOf(context).scale(16) > 22
            ? 112.0
            : 40.0;
        final actionWidth = constraints.hasBoundedWidth
            ? math.min(constraints.maxWidth, dimension + captionReserve)
            : dimension;
        return Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SizedBox(
            key: const ValueKey('expressive-vpn-button'),
            width: actionWidth,
            child: Semantics(
              label: widget.label,
              button: true,
              enabled: widget.onPressed != null,
              child: Listener(
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerEnd,
                onPointerCancel: _pointerEnd,
                child: AnimatedBuilder(
                  animation: _motion,
                  child: ExcludeSemantics(child: accessibleLabel),
                  builder: (context, label) {
                    final mix = _currentMix;
                    final tone = _currentTones;
                    final breath =
                        1 +
                        .016 *
                            _energy *
                            mix.triangle *
                            math.pow(math.sin(_activity.value * math.pi), 2);
                    final geometry = _HeroOutline(
                      mix: mix,
                      turns: _turn.value,
                      points: _points,
                    );
                    final signal = _visibleSignal;
                    return Stack(
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              heightFactor: 1,
                              child: SizedBox.square(
                                key: const ValueKey('vpn-hero-shape'),
                                dimension: dimension,
                                child: RepaintBoundary(
                                  child: Transform.scale(
                                    key: const ValueKey(
                                      'vpn-hero-motion-transform',
                                    ),
                                    scale:
                                        (_press.value *
                                                breath *
                                                _confirmation.value)
                                            .clamp(
                                              .9,
                                              _VpnMotion.maxConfirmationScale,
                                            )
                                            .toDouble(),
                                    transformHitTests: false,
                                    child: CustomPaint(
                                      painter: _VpnShapePainter(
                                        geometry,
                                        tone.background,
                                        signal: signal,
                                        signalInk: tone.ink,
                                      ),
                                      child: ClipPath(
                                        clipper: _VpnClipper(geometry),
                                        child: Center(
                                          child: ExcludeSemantics(
                                            child: _usesMark
                                                ? SizedBox.square(
                                                    dimension: dimension * .49,
                                                    child: CustomPaint(
                                                      key: const ValueKey(
                                                        'vpn-route-monogram',
                                                      ),
                                                      painter:
                                                          _RouteMonogramPainter(
                                                            ink: tone.ink,
                                                            background:
                                                                tone.background,
                                                            connected:
                                                                _stageFor(
                                                                  widget,
                                                                ) ==
                                                                _HeroStage
                                                                    .connected,
                                                          ),
                                                    ),
                                                  )
                                                : Icon(
                                                    widget.icon,
                                                    color: tone.ink,
                                                    size: dimension * .31,
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              height: style.spacing(
                                4,
                                component: ThemeComponentId.hero,
                              ),
                            ),
                            label!,
                          ],
                        ),
                        // The silhouette only clips its artwork and state
                        // layer. The one semantic/keyboard/touch target does
                        // not shrink, move or vanish as the shape morphs.
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              customBorder: _HeroInkBorder(geometry, dimension),
                              onTap: widget.onPressed == null
                                  ? null
                                  : _handleTap,
                              onTapCancel: _clearGestureFeedback,
                              enableFeedback: false,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildClientAction(BuildContext context, HomeDesign design) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final instrument =
        design == HomeDesign.instrument || design == HomeDesign.prism;
    final forma = design == HomeDesign.mosaic || design == HomeDesign.obsidian;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(
          constraints.hasBoundedWidth ? constraints.maxWidth : 320.0,
          488.0,
        );
        final baseCaptionStyle = theme.textTheme.titleMedium?.copyWith(
          fontWeight: style.weight(FontWeight.w600),
        );
        const padding = 18.0;
        const glyphSize = 28.0;
        // Choose one caption arrangement for every action at this width and
        // text scale. One long localized verb cannot reflow the control.
        final vertical =
            !instrument &&
            (width < 196 ||
                [
                  widget.label,
                  for (final key in [
                    'Connect',
                    'Disconnect',
                    'Add server',
                    'Cancel',
                    'Wait',
                    'Stopping…',
                  ])
                    getLocalText.s(key),
                ].any(
                  (label) => !ExpressiveThemeExtension.labelFits(
                    context,
                    label,
                    baseCaptionStyle,
                    width - padding * 2 - glyphSize - 14,
                    maxLines: 1,
                  ),
                ));
        final minimumHeight = instrument
            ? 48.0
            : forma
            ? 68.0
            : 62.0;
        final ring = math.min(
          widget.size.clamp(126.0, 204.0).toDouble(),
          math.max(0.0, width - 8),
        );
        return Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SizedBox(
            key: const ValueKey('expressive-vpn-button'),
            width: width,
            child: Semantics(
              label: widget.label,
              button: true,
              enabled: widget.onPressed != null,
              child: Listener(
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerEnd,
                onPointerCancel: _pointerEnd,
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, _) {
                    final tone = _currentTones;
                    final mix = _currentMix;
                    final outerRadius = 28.0 + 5 * mix.flower;
                    final shape = RoundedRectangleBorder(
                      borderRadius: instrument
                          ? BorderRadius.circular(18)
                          : forma
                          ? BorderRadiusDirectional.only(
                              topStart: Radius.circular(9 + 3 * mix.square),
                              topEnd: Radius.circular(outerRadius),
                              bottomStart: Radius.circular(outerRadius),
                              bottomEnd: Radius.circular(outerRadius),
                            )
                          : BorderRadius.circular(9),
                    );
                    final captionStyle = baseCaptionStyle?.copyWith(
                      color: instrument
                          ? (widget.onPressed != null || widget.transitioning
                                ? cs.onSurface
                                : cs.onSurfaceVariant)
                          : tone.ink,
                    );
                    final id = !widget.transitioning ? widget.aliasId : null;
                    final alias = id == null
                        ? null
                        : style.labelOverride(context, id);
                    final caption = alias == null || alias == widget.label
                        ? Text(
                            widget.label,
                            style: captionStyle,
                            textAlign: instrument || vertical
                                ? TextAlign.center
                                : TextAlign.start,
                          )
                        : ThemeActionLabel(
                            canonical: widget.label,
                            id: id!,
                            style: captionStyle,
                          );
                    Widget glyph(double size) => _usesMark
                        ? SizedBox.square(
                            dimension: size,
                            child: CustomPaint(
                              painter: _RouteMonogramPainter(
                                ink: tone.ink,
                                background: tone.background,
                                connected:
                                    _stageFor(widget) == _HeroStage.connected,
                              ),
                            ),
                          )
                        : Icon(widget.icon, color: tone.ink, size: size);

                    final Widget visual;
                    if (instrument) {
                      // Equally treated ticks are decoration, not a fictional
                      // completion meter, latency value or signal strength.
                      final tickInk = widget.active
                          ? cs.primary
                          : widget.transitioning
                          ? cs.secondary
                          : cs.outline;
                      visual = Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: ring,
                            child: CustomPaint(
                              key: const ValueKey('pult-dial-ticks'),
                              painter: _ClientDialTicksPainter(tickInk),
                              child: Center(
                                child: SizedBox.square(
                                  key: const ValueKey('pult-dial-face'),
                                  dimension: ring * .74,
                                  child: Material(
                                    color: tone.background,
                                    shape: CircleBorder(
                                      side: BorderSide(color: tickInk),
                                    ),
                                    animationDuration: Duration.zero,
                                    child: Center(child: glyph(ring * .34)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: caption,
                          ),
                        ],
                      );
                    } else {
                      visual = Material(
                        key: forma
                            ? const ValueKey('forma-action-surface')
                            : const ValueKey('atlas-action-surface'),
                        color: tone.background,
                        shape: shape,
                        animationDuration: Duration.zero,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: minimumHeight),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: padding,
                              vertical: 13,
                            ),
                            child: vertical
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      glyph(glyphSize),
                                      const SizedBox(height: 8),
                                      caption,
                                    ],
                                  )
                                : Row(
                                    children: [
                                      glyph(glyphSize),
                                      const SizedBox(width: 14),
                                      Expanded(child: caption),
                                    ],
                                  ),
                          ),
                        ),
                      );
                    }
                    return Stack(
                      key: ValueKey('client-action-${design.name}'),
                      children: [
                        Transform.scale(
                          scale: _press.value.clamp(.94, 1).toDouble(),
                          transformHitTests: false,
                          child: ExcludeSemantics(
                            child: SizedBox(width: width, child: visual),
                          ),
                        ),
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              customBorder: shape,
                              onTap: widget.onPressed == null
                                  ? null
                                  : _handleTap,
                              onTapCancel: _clearGestureFeedback,
                              enableFeedback: false,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSignal(BuildContext context) {
    final theme = Theme.of(context);
    final style = ExpressiveThemeExtension.of(context);
    final phase = _signalBreath!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(488.0, constraints.maxWidth)
            : 360.0;
        final scale = MediaQuery.textScalerOf(context).scale(16);
        final captionWidth = width * .71 - 81; // icon, divider, gaps
        final horizontalStyle = theme.textTheme.titleLarge?.copyWith(
          fontWeight: style.weight(FontWeight.w600),
        );
        // Measure the actual localized verbs at the requested type scale.
        // Choose one composition for every state at this width, so a change
        // in tunnel state never makes the action jump between row/column.
        final horizontal =
            width >= 312 &&
            scale <= 21 &&
            [
              widget.label,
              for (final key in [
                'Connect',
                'Disconnect',
                'Add server',
                'Cancel',
                'Wait',
                'Stopping…',
              ])
                getLocalText.s(key),
            ].every(
              (label) => ExpressiveThemeExtension.labelFits(
                context,
                label,
                horizontalStyle,
                captionWidth,
              ),
            );
        final minHeight = (width * .465).clamp(142.0, 204.0);
        return Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: SizedBox(
            key: const ValueKey('expressive-vpn-button'),
            width: width,
            child: Semantics(
              label: widget.label,
              button: true,
              enabled: widget.onPressed != null,
              child: Listener(
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerEnd,
                onPointerCancel: _pointerEnd,
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, _) {
                    final mix = _currentMix;
                    final tone = _currentTones;
                    final painter = SignalHeroPainter(
                      geometry: SignalHeroGeometry(
                        starting: mix.triangle,
                        connected: mix.flower,
                        stopping: mix.square,
                        energy: _decorative ? _energy : 0,
                        direction: Directionality.of(context),
                      ),
                      phase: phase,
                      background: tone.background,
                      ink: tone.ink,
                      // The shape alone compresses; content and action
                      // target stay upright and fixed through every frame.
                      scale: (_press.value * _confirmation.value).clamp(.94, 1),
                    );
                    final captionStyle =
                        (horizontal
                                ? theme.textTheme.titleLarge
                                : theme.textTheme.titleMedium)
                            ?.copyWith(
                              color: tone.ink,
                              fontWeight: style.weight(FontWeight.w600),
                            );
                    final id = !widget.transitioning ? widget.aliasId : null;
                    final label = id == null
                        ? Text(
                            widget.label,
                            style: captionStyle,
                            textAlign: TextAlign.center,
                          )
                        : ThemeActionLabel(
                            canonical: widget.label,
                            id: id,
                            style: captionStyle,
                          );
                    final glyph = Icon(
                      widget.icon,
                      key: const ValueKey('signal-hero-icon'),
                      color: tone.ink,
                      size: horizontal ? 44 : 34,
                    );
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            key: _signalCanvas,
                            child: CustomPaint(
                              key: const ValueKey('signal-hero-shape'),
                              painter: painter,
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: minHeight),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: width * .145,
                              vertical: horizontal ? 32 : 30,
                            ),
                            child: Center(
                              child: ExcludeSemantics(
                                child: horizontal
                                    ? Row(
                                        children: [
                                          glyph,
                                          const SizedBox(width: 19),
                                          SizedBox(
                                            width: 1,
                                            height: 34,
                                            child: ColoredBox(
                                              color: tone.ink.withValues(
                                                alpha: .28,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 17),
                                          Expanded(child: label),
                                        ],
                                      )
                                    : Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          glyph,
                                          const SizedBox(height: 8),
                                          label,
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              customBorder: SignalHeroInkBorder(painter),
                              onTap: widget.onPressed == null
                                  ? null
                                  : _handleTap,
                              onTapCancel: _clearGestureFeedback,
                              enableFeedback: false,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Monogram from MonetBox's own docs/branding/monetbox.svg. The terminal
/// openings close on confirmed connection, never on a pending request.
class _RouteMonogramPainter extends CustomPainter {
  const _RouteMonogramPainter({
    required this.ink,
    required this.background,
    required this.connected,
  });

  final Color ink;
  final Color background;
  final bool connected;

  @override
  void paint(Canvas canvas, Size size) {
    const unit = 64.0;
    final scale = size.shortestSide / unit;
    canvas.save();
    canvas.translate(
      (size.width - unit * scale) / 2,
      (size.height - unit * scale) / 2,
    );
    canvas.scale(scale);
    final route = Path()
      ..moveTo(11, 45)
      ..lineTo(11, 20)
      ..quadraticBezierTo(11, 12.8, 17.2, 18)
      ..lineTo(32, 31)
      ..lineTo(46.8, 18)
      ..quadraticBezierTo(53, 12.8, 53, 20)
      ..lineTo(53, 45);
    canvas.drawPath(
      route,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final x in [11.0, 53.0]) {
      canvas.drawCircle(Offset(x, 45), 7.2, Paint()..color = ink);
      if (!connected) {
        canvas.drawCircle(Offset(x, 45), 3, Paint()..color = background);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RouteMonogramPainter oldDelegate) =>
      ink != oldDelegate.ink ||
      background != oldDelegate.background ||
      connected != oldDelegate.connected;
}

/// The ink state layer follows the painted contour while the gesture target
/// retains its stable rectangular bounds (including the caption).
class _HeroInkBorder extends ShapeBorder {
  const _HeroInkBorder(this.outline, this.dimension);
  final _HeroOutline outline;
  final double dimension;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => outline
      .path(Size.square(dimension))
      .shift(rect.topLeft + Offset((rect.width - dimension) / 2, 0));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => _HeroInkBorder(outline, dimension * t);
}

/// All four original geometric silhouettes share the same polar sampling and
/// derivatives. This makes path interpolation continuous (even if native
/// statuses interrupt it) and keeps each contour smooth instead of faceted.
typedef _Polar = ({double radius, double derivative});
typedef _HeroPoint = ({
  double x,
  double y,
  _Polar idle,
  _Polar triangle,
  _Polar flower,
  _Polar square,
});

class _HeroOutline {
  _HeroOutline({required this.mix, required this.points, this.turns = 0});

  final _ShapeMix mix;
  final List<_HeroPoint> points;
  final double turns;
  Size? _lastSize;
  Path? _lastPath;
  static const _sampleCount = 96;
  static const _step = 2 * math.pi / _sampleCount;

  /// A convex equilateral triangle rounded by a circular offset: three true
  /// straight sides joining smooth circular corners. Unlike a three-lobe sine
  /// wave the sides never pinch inward. Compute the outermost intersection of
  /// a radial ray with a corner disk or offset side and its derivative.
  static _Polar _triangle(double theta) {
    const vertex = .46;
    const rounding = .52;
    var outer = 0.0;
    var derivative = 0.0;
    for (var i = 0; i < 3; i++) {
      final angle = theta - i * 2 * math.pi / 3;
      final along = vertex * math.cos(angle);
      final root = math.sqrt(
        rounding * rounding - vertex * vertex + along * along,
      );
      final candidate = along + root;
      if (candidate > outer) {
        outer = candidate;
        derivative = -vertex * math.sin(angle) * (1 + along / root);
      }

      // Outward side normal halfway between neighboring vertex directions.
      final normalAngle = angle - math.pi / 3;
      final normal = math.cos(normalAngle);
      if (normal <= 0) continue;
      final side = (vertex / 2 + rounding) / normal;
      final projection = side * math.sin(normalAngle);
      if (projection.abs() <= vertex * math.sqrt(3) / 2 && side > outer) {
        outer = side;
        derivative = side * math.tan(normalAngle);
      }
    }
    return (radius: outer, derivative: derivative);
  }

  /// A soft, nearly square superellipse with broad, flat sides for release.
  static _Polar _squircle(double x, double y, double power) {
    const extent = .91;
    final sum = math.pow(x.abs(), power) + math.pow(y.abs(), power);
    final radius = math.pow(sum, -1 / power).toDouble() * extent;
    final derivative =
        (-math.pow(sum, -1 / power - 1) *
                (-y * x.sign * math.pow(x.abs(), power - 1) +
                    x * y.sign * math.pow(y.abs(), power - 1)))
            .toDouble() *
        extent;
    return (radius: radius, derivative: derivative);
  }

  static final stockPoints = samplesFor(_defaultContour);

  static List<_HeroPoint> samplesFor(_ContourSpec spec) =>
      List.generate(_sampleCount, (i) {
        final theta = i * _step;
        final x = math.cos(theta);
        final y = math.sin(theta);
        final phase = spec.lobes * theta;
        final amplitude = spec.amplitudePermille / 1000;
        final flower = (
          radius: .926 + amplitude * math.cos(phase),
          derivative: -amplitude * spec.lobes * math.sin(phase),
        );
        final idle = spec.idleOverride == ThemeHero.cookie
            ? flower
            : switch (spec.idleOverride ?? spec.variant) {
                ThemeHero.cookie => _squircle(x, y, 2.7),
                ThemeHero.squircle => _squircle(x, y, 3.2),
                ThemeHero.rounded => (radius: .90, derivative: 0.0),
              };
        final connected = switch (spec.connected) {
          ThemeHero.cookie => flower,
          ThemeHero.squircle => _squircle(x, y, 4.0),
          ThemeHero.rounded => (radius: .976, derivative: 0.0),
        };
        return (
          x: x,
          y: y,
          idle: idle,
          triangle: _triangle(theta),
          flower: connected,
          square: _squircle(x, y, 4.2),
        );
      }, growable: false);

  Path path(Size size) {
    if (_lastSize == size && _lastPath != null) return _lastPath!;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    // Rotate the contour and its tangents, not the painted mark, text or
    // touch area. One trig pair per path, independent of the frame rate.
    final angle = (turns % 1) * 2 * math.pi;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    Offset rotate(double x, double y) =>
        Offset(x * cos - y * sin, x * sin + y * cos);
    final curve = [
      for (final p in points)
        () {
          final r =
              p.idle.radius +
              mix.triangle * (p.triangle.radius - p.idle.radius) +
              mix.flower * (p.flower.radius - p.idle.radius) +
              mix.square * (p.square.radius - p.idle.radius);
          final dr =
              p.idle.derivative +
              mix.triangle * (p.triangle.derivative - p.idle.derivative) +
              mix.flower * (p.flower.derivative - p.idle.derivative) +
              mix.square * (p.square.derivative - p.idle.derivative);
          return (
            point: center + rotate(r * p.x, r * p.y) * radius,
            tangent:
                rotate(dr * p.x - r * p.y, dr * p.y + r * p.x) *
                (radius * _step / 3),
          );
        }(),
    ];
    final path = Path()..moveTo(curve.first.point.dx, curve.first.point.dy);
    for (var i = 0; i < curve.length; i++) {
      final current = curve[i];
      final next = curve[(i + 1) % curve.length];
      final control1 = current.point + current.tangent;
      final control2 = next.point - next.tangent;
      path.cubicTo(
        control1.dx,
        control1.dy,
        control2.dx,
        control2.dy,
        next.point.dx,
        next.point.dy,
      );
    }
    _lastSize = size;
    return _lastPath = path..close();
  }

  bool differsFrom(_HeroOutline old) =>
      mix != old.mix || turns != old.turns || !identical(points, old.points);
}

class _VpnShapePainter extends CustomPainter {
  const _VpnShapePainter(
    this.geometry,
    this.background, {
    this.signal,
    this.signalInk,
  });

  final _HeroOutline geometry;
  final Color background;
  final _OrbitSignal? signal;
  final Color? signalInk;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = geometry.path(size);
    canvas.drawPath(outline, Paint()..color = background);
    final orbit = signal;
    final ink = signalInk;
    if (orbit == null || ink == null || orbit.opacity <= 0) return;
    // One vector stroke inside the silhouette, no shader/blur/saveLayer and
    // no competing full-screen ring. The upright action glyph stays foremost.
    canvas.save();
    canvas.clipPath(outline);
    canvas.drawArc(
      Rect.fromCircle(
        center: size.center(Offset.zero),
        radius: size.shortestSide * .337,
      ),
      orbit.phase * 2 * math.pi,
      orbit.sweep * 2 * math.pi,
      false,
      Paint()
        ..color = ink.withValues(alpha: orbit.opacity.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (size.shortestSide * .016).clamp(1.8, 3.2)
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VpnShapePainter oldDelegate) =>
      background != oldDelegate.background ||
      geometry.differsFrom(oldDelegate.geometry) ||
      signal != oldDelegate.signal ||
      signalInk != oldDelegate.signalInk;
}

class _VpnClipper extends CustomClipper<Path> {
  const _VpnClipper(this.geometry);
  final _HeroOutline geometry;

  @override
  Path getClip(Size size) => geometry.path(size);

  @override
  bool shouldReclip(_VpnClipper oldClipper) =>
      geometry.differsFrom(oldClipper.geometry);
}

/// A neutral, fixed radial bezel. All ticks have equal ink; no measured
/// quantity is implied by their count, angle or extent.
class _ClientDialTicksPainter extends CustomPainter {
  const _ClientDialTicksPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 44; index++) {
      final angle = -math.pi / 2 + index * 2 * math.pi / 44;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final outer = math.max(0.0, radius - 4);
      final inner = math.max(0.0, outer - (index.isEven ? 8 : 5));
      canvas.drawLine(
        center + direction * inner,
        center + direction * outer,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ClientDialTicksPainter oldDelegate) =>
      oldDelegate.ink != ink;
}
