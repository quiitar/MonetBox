import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../ui/motion/expressive_motion.dart';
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
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final ShapeBorder? customBorder;
  final Color? color;

  /// Use zero when color/shape are already interpolated by an outer motion.
  /// This prevents Material from restarting an implicit animation every frame.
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

  @override
  Widget build(BuildContext context) {
    final shape =
        customBorder ?? RoundedRectangleBorder(borderRadius: borderRadius);
    return _PressFeedback(
      enabled: onTap != null || onLongPress != null,
      pressScale: pressScale,
      child: Material(
        color: color ?? Colors.transparent,
        shape: shape,
        animationDuration: ExpressiveMotion.duration(
          context,
          surfaceAnimationDuration ?? ExpressiveMotion.effects,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // A conventional M3 ink ripple is lightweight and does not require
          // the optional InkSparkle shader asset in widget tests or releases.
          // Reduced motion keeps the stationary native focus/press state
          // layer but removes the expanding splash.
          splashFactory: ExpressiveMotion.reduce(context)
              ? NoSplash.splashFactory
              : splashFactory ?? InkRipple.splashFactory,
          onTap: onTap,
          onLongPress: onLongPress,
          customBorder: shape,
          focusNode: focusNode,
          autofocus: autofocus,
          onFocusChange: onFocusChange,
          onHover: onHover,
          enableFeedback: enableFeedback,
          child: Padding(padding: padding, child: child),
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

  void _press() => ExpressiveMotion.move(
    _scale,
    widget.pressScale,
    reduceMotion: false,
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
    if (!(_reduced ?? ExpressiveMotion.reduce(context))) _press();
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
    reduceMotion: _reduced ?? ExpressiveMotion.reduce(context),
    profile: ExpressiveMotion.pressSpring,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = ExpressiveMotion.reduce(context);
    if (_reduced == reduced) return;
    _reduced = reduced;
    if (reduced) {
      // A settings change mid-gesture stops the presentation transform, not
      // the gesture itself. Pointer-up/cancel still releases its state.
      _scale.value = 1;
    } else if (_pointer != null && widget.enabled) {
      _press();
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
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  /// Secondary controls within an already-tonal card may omit their own disk.
  /// The touch target, shape, ink ripple and press spring remain identical.
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = Semantics(
      button: true,
      enabled: onPressed != null,
      child: SizedBox.square(
        dimension: 48,
        child: ExpressivePressable(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          color: tonal ? scheme.surfaceContainerHigh : Colors.transparent,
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
    with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(vsync: this);
  bool _repeating = false;

  void _sync() {
    final reduced = ExpressiveMotion.reduce(context);
    // Offstage tabs are retained, and a nonopaque dialog still paints the
    // route underneath it. Neither should consume frames for a pending fetch.
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    if (reduced) {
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
      if (!_repeating) {
        // repeat() starts from the current phase, including halfway through
        // a completion settle if a new request has just arrived.
        _turns.repeat(period: ExpressiveMotion.refreshTurn);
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
        duration: Duration(
          milliseconds: (left * ExpressiveMotion.quickSpatial.inMilliseconds)
              .round()
              .clamp(
                ExpressiveMotion.pressDown.inMilliseconds,
                ExpressiveMotion.quickSpatial.inMilliseconds,
              ),
        ),
        curve: ExpressiveMotion.effectsCurve,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ExpressiveRotatingIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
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
    if (ExpressiveMotion.reduce(context)) return meter(end);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: end),
      duration: ExpressiveMotion.spatial,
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

  void _sync() => ExpressiveMotion.move(
    _height,
    widget.expanded ? 1 : 0,
    reduceMotion: ExpressiveMotion.reduce(context),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _sync();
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
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  clipBehavior: Clip.antiAlias,
  constraints: constraints,
  keyboardInset: keyboardInset,
  safeBottom: safeBottom,
  sheetAnimationStyle: ExpressiveMotion.reduce(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: ExpressiveMotion.spatial,
          reverseDuration: ExpressiveMotion.reverse,
          curve: ExpressiveMotion.spatialCurve,
          reverseCurve: ExpressiveMotion.effectsCurve,
        ),
);

void showExpressiveSnack(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: _cardRadius),
    ),
    snackBarAnimationStyle: ExpressiveMotion.reduce(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(duration: ExpressiveMotion.effects),
  );
}
