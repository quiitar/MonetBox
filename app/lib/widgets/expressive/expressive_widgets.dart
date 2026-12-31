import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../models/home_design.dart';
import '../../models/theme_appearance.dart';
import '../../models/theme_personalization.dart';
import '../../models/theme_feedback.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../ui/theme/client_design.dart';
import '../../ui/theme/expressive_theme_extension.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import '../app_bottom_sheet.dart';

part 'expressive_top_bar.dart';

const _pillRadius = BorderRadius.all(Radius.circular(999));
const _cardRadius = BorderRadius.all(Radius.circular(24));

/// Adjacent settings rows share the large outer radii and smaller seams.
BorderRadius expressiveIslandRadius(int index, int count) =>
    BorderRadius.vertical(
      top: Radius.circular(index == 0 ? 24 : 6),
      bottom: Radius.circular(index == count - 1 ? 24 : 6),
    );

/// A tonal surface with an ink response and an interruptible press spring.
/// The paint transform does not shrink the 48dp (or larger) hit surface.
class ExpressivePressable extends StatelessWidget {
  const ExpressivePressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius = _cardRadius,
    this.component = ThemeComponentId.card,
    this.customBorder,
    this.color,
    this.surfaceAnimationDuration,
    this.splashFactory,
    this.pressScale = .97,
    this.padding = EdgeInsets.zero,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
    this.onHover,
    this.enableFeedback = true,
    this.feedbackAction,
    this.feedbackLongPressAction,
    this.feedbackManagedByOwner = false,
    this.allowCustomFeedback = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final ThemeComponentId component;
  final ShapeBorder? customBorder;
  final Color? color;

  /// Defaults to an atomic surface and inherited ink update. Material also
  /// animates its DefaultTextStyle; a delayed old ink on a new opaque surface
  /// can become unreadable. Opt in only for a checked explicit local effect.
  final Duration? surfaceAnimationDuration;

  /// Optional alternate feedback for a control with its own moving surface.
  /// Reduced motion always disables the expanding ink splash.
  final InteractiveInkFeatureFactory? splashFactory;
  final double pressScale;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHover;
  final bool enableFeedback;
  final ThemeFeedbackAction? feedbackAction;
  final ThemeFeedbackAction? feedbackLongPressAction;

  /// Use when the guarded callback itself owns feedback, including its
  /// original HapticService cue and platform click fallback. The wrapper
  /// never dispatches a second action in that case.
  final bool feedbackManagedByOwner;

  /// Specialty/safety paths can retain stock handling until audited.
  final bool allowCustomFeedback;

  @override
  Widget build(BuildContext context) {
    final style = ExpressiveThemeExtension.of(context);
    final shape =
        customBorder ?? style.shape(borderRadius, component: component);
    final colors = Theme.of(context).colorScheme;
    final feedback = ThemeFeedbackScope.maybeOf(context, listen: true);
    final canManage =
        feedback != null &&
        (feedback.silent ||
            (allowCustomFeedback &&
                (enableFeedback ||
                    feedbackAction != null ||
                    feedbackLongPressAction != null)));
    final managedTap = canManage && !feedbackManagedByOwner;
    final managedLong =
        canManage &&
        (!feedbackManagedByOwner || feedbackLongPressAction != null);
    final intercept =
        feedback != null &&
        (managedTap ||
            managedLong ||
            feedbackManagedByOwner ||
            feedback.silent);
    VoidCallback? gesture(VoidCallback? callback, {required bool longPress}) {
      if (callback == null || !(longPress ? managedLong : managedTap)) {
        return callback;
      }
      return () {
        final action = longPress
            ? feedbackLongPressAction ??
                  ThemeFeedbackRoleScope.actionOf(
                    context,
                    fallback: ThemeFeedbackAction.commonLongPress,
                  )
            : feedbackAction ??
                  ThemeFeedbackRoleScope.actionOf(
                    context,
                    fallback: ThemeFeedbackAction.commonTap,
                  );
        final stock = enableFeedback
            ? longPress
                  ? ThemeFeedbackStockCues.materialLongPress
                  : ThemeFeedbackStockCues.materialTap
            : ThemeFeedbackStockCues.silent;
        ThemeFeedbackScope.recordAccepted(
          context,
          action,
          stock: stock,
          legacyMaterialTap: enableFeedback && !longPress,
          legacyMaterialLongPress: enableFeedback && longPress,
        );
        callback();
      };
    }

    return _PressFeedback(
      enabled: onTap != null || onLongPress != null,
      pressScale: pressScale,
      child: Material(
        color: style.cardSurface(colors, color ?? Colors.transparent),
        shape: shape,
        animationDuration: ExpressiveMotion.duration(
          context,
          surfaceAnimationDuration ?? Duration.zero,
          group: ThemeMotionGroup.press,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // A conventional M3 ink ripple is lightweight and does not require
          // the optional InkSparkle shader asset in widget tests or releases.
          // Reduced motion keeps the stationary native focus/press state
          // layer but removes the expanding splash.
          splashFactory:
              ExpressiveMotion.reduce(context, group: ThemeMotionGroup.press)
              ? NoSplash.splashFactory
              : splashFactory ?? InkRipple.splashFactory,
          onTap: gesture(onTap, longPress: false),
          onLongPress: gesture(onLongPress, longPress: true),
          customBorder: shape,
          focusNode: focusNode,
          autofocus: autofocus,
          onFocusChange: onFocusChange,
          onHover: onHover,
          enableFeedback: enableFeedback && !intercept,
          child: Padding(
            padding:
                component == ThemeComponentId.card &&
                    color != null &&
                    color != Colors.transparent &&
                    style.component(component)?.paddingDp != null
                ? EdgeInsets.all(
                    style.padding(0, max: 16, component: component),
                  ).add(padding)
                : padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Passive motion: InkWell/PopupMenuButton retain their original gestures.
class _PressFeedback extends StatefulWidget {
  const _PressFeedback({
    required this.enabled,
    required this.child,
    this.pressScale = .97,
  });

  final bool enabled;
  final Widget child;
  final double pressScale;

  @override
  State<_PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<_PressFeedback>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  int? _pointer;
  Offset? _origin;
  bool? _reduced;
  ThemeMotion? _motionMode;
  ThemeMotionCustomization? _customMotion;

  void _press() => ExpressiveMotion.move(
    _scale,
    1 -
        (1 - widget.pressScale) *
            ExpressiveMotion.intensity(context, ThemeMotionGroup.press),
    reduceMotion: false,
    motionContext: context,
    group: ThemeMotionGroup.press,
    profile: ExpressiveMotion.pressDownSpring,
  );

  void _down(PointerDownEvent event) {
    if (!widget.enabled ||
        _pointer != null ||
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    _pointer = event.pointer;
    _origin = event.position;
    if (!(_reduced ??
        ExpressiveMotion.reduce(context, group: ThemeMotionGroup.press))) {
      _press();
    }
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer == _pointer &&
        (event.position - _origin!).distance > kTouchSlop) {
      _release(event);
    }
  }

  void _release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _origin = null;
    _reset();
  }

  void _reset() => ExpressiveMotion.move(
    _scale,
    1,
    reduceMotion:
        _reduced ??
        ExpressiveMotion.reduce(context, group: ThemeMotionGroup.press),
    motionContext: context,
    group: ThemeMotionGroup.press,
    profile: ExpressiveMotion.pressSpring,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = ExpressiveMotion.modeOf(context);
    final custom = ExpressiveThemeExtension.of(
      context,
    ).motion(ThemeMotionGroup.press);
    if (_motionMode == mode && _customMotion == custom) return;
    _motionMode = mode;
    _customMotion = custom;
    final reduced = ExpressiveMotion.reduce(
      context,
      group: ThemeMotionGroup.press,
    );
    _reduced = reduced;
    if (reduced) {
      // A settings change mid-gesture stops the presentation transform, not
      // the gesture itself. Pointer-up/cancel still releases its state.
      _scale.value = 1;
    } else if (_pointer != null && widget.enabled) {
      _press();
    } else if (_scale.isAnimating) {
      _reset();
    }
  }

  @override
  void didUpdateWidget(_PressFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _pointer = null;
      _origin = null;
      _reset();
    } else if (oldWidget.pressScale != widget.pressScale &&
        _pointer != null &&
        widget.enabled &&
        !(_reduced ?? false)) {
      _press();
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _release,
    onPointerCancel: _release,
    child: AnimatedBuilder(
      animation: _scale,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: _scale.value,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}

/// Independent circular app-bar action with a stable 48dp touch target.
class ExpressiveIconButton extends StatelessWidget {
  const ExpressiveIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.tonal = true,
    this.feedbackAction,
    this.feedbackManagedByOwner = false,
    this.allowCustomFeedback = true,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  /// Secondary controls within an already-tonal card may omit their own disk.
  /// The touch target, shape, ink ripple and press spring remain identical.
  final bool tonal;
  final ThemeFeedbackAction? feedbackAction;
  final bool feedbackManagedByOwner;
  final bool allowCustomFeedback;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final header = _ClientTopBarActionScope.maybeOf(context);
    final design = ClientDesign.of(context);
    final side = tonal
        ? BorderSide(color: scheme.outlineVariant)
        : BorderSide.none;
    final shape = switch (design) {
      HomeDesign.editorial => CircleBorder(side: side),
      HomeDesign.instrument => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: side,
      ),
      HomeDesign.mosaic => const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.only(
          topStart: Radius.circular(18),
          topEnd: Radius.circular(10),
          bottomStart: Radius.circular(10),
          bottomEnd: Radius.circular(18),
        ),
      ),
      _ => const CircleBorder(),
    };
    final surface = switch (design) {
      HomeDesign.editorial => Colors.transparent,
      HomeDesign.instrument => scheme.surfaceContainerLow,
      _ => scheme.surfaceContainerHigh,
    };
    final button = Semantics(
      button: true,
      enabled: onPressed != null,
      child: SizedBox.square(
        dimension: 48,
        child: ExpressivePressable(
          onTap: onPressed,
          feedbackAction: feedbackAction,
          feedbackManagedByOwner: feedbackManagedByOwner,
          allowCustomFeedback: allowCustomFeedback,
          customBorder: header?.shape ?? shape,
          color: tonal ? header?.surface ?? surface : Colors.transparent,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(
                size: 22,
                color: onPressed == null
                    ? scheme.onSurface.withValues(alpha: .38)
                    : color ??
                          (tonal ? scheme.onSurface : scheme.onSurfaceVariant),
              ),
              child: icon,
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Runs only while refreshing. When a request completes, continue forward
/// from the current angle to the upright icon rather than snapping it back.
class ExpressiveRotatingIcon extends StatefulWidget {
  const ExpressiveRotatingIcon({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  State<ExpressiveRotatingIcon> createState() => _ExpressiveRotatingIconState();
}

class _ExpressiveRotatingIconState extends State<ExpressiveRotatingIcon>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _turns = AnimationController(vsync: this);
  bool _repeating = false;
  Duration? _period;
  late bool _foreground =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _sync() {
    final reduced = !ExpressiveMotion.decorative(
      context,
      group: ThemeMotionGroup.refresh,
    );
    // Offstage tabs are retained, and a nonopaque dialog still paints the
    // route underneath it. System overlays can also leave this route current
    // while the app is inactive. None should tick for a pending fetch.
    final visible =
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    // A completed fetch is already settled when returning to the app. Keep
    // the actual angle only for a still-pending operation.
    if (reduced || (!_foreground && !widget.active)) {
      if (_turns.isAnimating || _turns.value != 0) _turns.value = 0;
      _repeating = false;
      return;
    }
    if (!visible) {
      if (_turns.isAnimating) _turns.stop();
      _repeating = false;
      return;
    }
    if (widget.active) {
      final period = ExpressiveMotion.duration(
        context,
        ExpressiveMotion.refreshTurn,
        group: ThemeMotionGroup.refresh,
      );
      if (!_repeating || _period != period) {
        _period = period;
        // repeat() starts from the current phase, including halfway through
        // a completion settle if a new request has just arrived.
        _turns.repeat(period: period);
        _repeating = true;
      }
      return;
    }
    if (_repeating) {
      _turns.stop();
      _repeating = false;
    }
    if (_turns.isAnimating) return; // already settling; do not restart it
    final left = 1 - _turns.value;
    if (_turns.value < .01) {
      if (_turns.value != 0) _turns.value = 0;
    } else if (left < .01) {
      if (_turns.value != 1) _turns.value = 1;
    } else {
      _turns.animateTo(
        1,
        duration: ExpressiveMotion.duration(
          context,
          Duration(
            milliseconds: (left * ExpressiveMotion.quickSpatial.inMilliseconds)
                .round()
                .clamp(
                  ExpressiveMotion.pressDown.inMilliseconds,
                  ExpressiveMotion.quickSpatial.inMilliseconds,
                ),
          ),
          group: ThemeMotionGroup.refresh,
        ),
        curve: ExpressiveMotion.spatialCurveFor(
          context,
          ThemeMotionGroup.refresh,
          baseline: ExpressiveMotion.effectsCurve,
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didUpdateWidget(ExpressiveRotatingIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turns, child: widget.child);
}

/// Determinate quota bars grow on first appearance and on live data changes.
class ExpressiveProgress extends StatelessWidget {
  const ExpressiveProgress({
    super.key,
    required this.value,
    this.indicatorKey,
    this.color,
  });

  final double value;
  final Key? indicatorKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget meter(double progress) => LinearProgressIndicator(
      key: indicatorKey,
      value: progress,
      minHeight: 6,
      borderRadius: _pillRadius,
      color: color ?? scheme.primary,
      backgroundColor: scheme.surfaceContainerHighest,
    );
    final end = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.refresh)) {
      return meter(end);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: end),
      duration: ExpressiveMotion.duration(
        context,
        ExpressiveMotion.spatial,
        group: ThemeMotionGroup.refresh,
      ),
      curve: ExpressiveMotion.effectsCurve,
      builder: (context, value, _) => meter(value),
    );
  }
}

/// Accordion and status layouts expand in-place with an interruptible spring.
/// Only expanded content is focusable or announced, including on collapse.
class ExpressiveExpansion extends StatefulWidget {
  const ExpressiveExpansion({
    super.key,
    required this.expanded,
    required this.child,
  });

  final bool expanded;
  final Widget child;

  @override
  State<ExpressiveExpansion> createState() => _ExpressiveExpansionState();
}

class _ExpressiveExpansionState extends State<ExpressiveExpansion>
    with SingleTickerProviderStateMixin {
  late final _height = AnimationController.unbounded(
    vsync: this,
    value: widget.expanded ? 1 : 0,
  );

  ThemeMotion? _mode;
  ThemeMotionCustomization? _customMotion;

  void _sync() => ExpressiveMotion.move(
    _height,
    widget.expanded ? 1 : 0,
    reduceMotion: ExpressiveMotion.reduce(
      context,
      group: ThemeMotionGroup.expand,
    ),
    motionContext: context,
    group: ThemeMotionGroup.expand,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = ExpressiveMotion.modeOf(context);
    final custom = ExpressiveThemeExtension.of(
      context,
    ).motion(ThemeMotionGroup.expand);
    if (_mode != mode || custom != _customMotion) {
      _mode = mode;
      _customMotion = custom;
      if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.expand) ||
          _height.isAnimating) {
        _sync();
      }
    }
  }

  @override
  void didUpdateWidget(ExpressiveExpansion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded != widget.expanded) _sync();
  }

  @override
  void dispose() {
    _height.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _height,
    child: widget.child,
    builder: (context, child) {
      if (!widget.expanded && !_height.isAnimating && _height.value <= 0) {
        return const SizedBox.shrink();
      }
      return ClipRect(
        child: Align(
          alignment: AlignmentDirectional.topCenter,
          heightFactor: _height.value.clamp(0.0, 1.0),
          child: ExcludeSemantics(
            excluding: !widget.expanded,
            child: ExcludeFocus(
              excluding: !widget.expanded,
              child: IgnorePointer(ignoring: !widget.expanded, child: child),
            ),
          ),
        ),
      );
    },
  );
}

/// Shared modal styling without replacing the platform drag, focus or insets.
Future<T?> showExpressiveBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = true,
  Color? backgroundColor,
  BoxConstraints? constraints,
  bool keyboardInset = true,
  bool safeBottom = true,
}) => showAppBottomSheet<T>(
  context: context,
  builder: builder,
  isScrollControlled: isScrollControlled,
  useRootNavigator: useRootNavigator,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
  showDragHandle: showDragHandle ?? enableDrag,
  useSafeArea: useSafeArea,
  backgroundColor:
      backgroundColor ?? Theme.of(context).colorScheme.surfaceContainerLow,
  barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: .38),
  shape: ExpressiveThemeExtension.of(context).shape(
    const BorderRadius.vertical(top: Radius.circular(28)),
    component: ThemeComponentId.sheet,
  ),
  clipBehavior: Clip.antiAlias,
  constraints: constraints,
  keyboardInset: keyboardInset,
  safeBottom: safeBottom,
  // Supply an unscaled stock style. The native modal helper is the sole
  // owner of group/system overrides and sheet geometry, for both entry paths.
  sheetAnimationStyle: const AnimationStyle(
    duration: ExpressiveMotion.spatial,
    reverseDuration: ExpressiveMotion.reverse,
    curve: ExpressiveMotion.spatialCurve,
    reverseCurve: ExpressiveMotion.effectsCurve,
  ),
);

void showExpressiveSnack(BuildContext context, String message) {
  final tokens = ExpressiveThemeExtension.of(context);
  final customization = tokens.component(ThemeComponentId.snack);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      shape: tokens.shape(_cardRadius, component: ThemeComponentId.snack),
      padding: customization?.paddingDp == null
          ? null
          : EdgeInsets.all(
              tokens.padding(0, component: ThemeComponentId.snack),
            ),
      margin: customization?.gapDp == null
          ? null
          : EdgeInsets.all(
              tokens.spacing(8, component: ThemeComponentId.snack),
            ),
    ),
    snackBarAnimationStyle:
        ExpressiveMotion.reduce(context, group: ThemeMotionGroup.sheets)
        ? AnimationStyle.noAnimation
        : AnimationStyle(
            duration: ExpressiveMotion.duration(
              context,
              ExpressiveMotion.effects,
              group: ThemeMotionGroup.sheets,
            ),
          ),
  );
}
