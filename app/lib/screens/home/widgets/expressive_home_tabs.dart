import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../services/ai_chat/chat_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../widgets/double_back_to_exit.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'unread_chat_badge.dart';

/// The sole top-level navigator. All three pages remain mounted while the
/// previous page fades out; only the selected destination accepts input,
/// exposes semantics/focus or runs tickers.
class ExpressiveHomeTabs extends StatefulWidget {
  const ExpressiveHomeTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.pages,
    this.chat,
  }) : assert(pages.length == 3),
       assert(selectedIndex >= 0 && selectedIndex < 3);

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final List<Widget> pages;
  final AiChatController? chat;

  @override
  State<ExpressiveHomeTabs> createState() => _ExpressiveHomeTabsState();
}

typedef _PageFrame = ({double opacity, double offset});

class _ExpressiveHomeTabsState extends State<ExpressiveHomeTabs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: ExpressiveMotion.quickSpatial,
    value: 1,
  );
  late int _target = widget.selectedIndex;
  late List<_PageFrame> _from = _restFrames(_target);
  double _direction = 1;

  List<_PageFrame> _restFrames(int target) => [
    for (var i = 0; i < 3; i++) (opacity: i == target ? 1.0 : 0.0, offset: 0.0),
  ];

  /// A small low-opacity overlap prevents a blank flash at the crossover.
  /// During a rapid reversal, begin from the actual painted frames rather
  /// than replacing the page or restarting an opacity/position at zero.
  _PageFrame _frame(int index) {
    final p = _transition.value;
    if (p >= 1) return (opacity: index == _target ? 1 : 0, offset: 0);
    final start = _from[index];
    if (index == _target) {
      final strongest = _from.every((frame) => frame.opacity <= start.opacity);
      final wait = strongest && start.opacity > 0 ? 0.0 : .28;
      final t = ((p - wait) / (1 - wait)).clamp(0.0, 1.0);
      final effect = ExpressiveMotion.effectsCurve.transform(t);
      final spatial = ExpressiveMotion.spatialCurve.transform(t);
      return (
        opacity: lerpDouble(start.opacity, 1, effect)!,
        offset: lerpDouble(
          start.opacity > 0 ? start.offset : 12 * _direction,
          0,
          spatial,
        )!,
      );
    }
    final t = (p / .42).clamp(0.0, 1.0);
    final effect = ExpressiveMotion.effectsCurve.transform(t);
    final spatial = ExpressiveMotion.spatialCurve.transform(t);
    return (
      opacity: start.opacity * (1 - effect),
      offset: start.offset - 8 * _direction * spatial,
    );
  }

  void _snap() {
    _target = widget.selectedIndex;
    _from = _restFrames(_target);
    _transition.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _snap();
  }

  @override
  void didUpdateWidget(ExpressiveHomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    if (ExpressiveMotion.reduce(context)) {
      _snap();
      return;
    }
    final previous = [for (var i = 0; i < 3; i++) _frame(i)];
    final next = widget.selectedIndex;
    // Keep the new target and the strongest actual outgoing frame. The fast
    // exit guarantees that any third frame is already visually negligible
    // (< 8% opacity); carrying it into another transition would ghost text.
    var outgoing = -1;
    for (var i = 0; i < previous.length; i++) {
      if (i != next &&
          (outgoing < 0 || previous[i].opacity > previous[outgoing].opacity)) {
        outgoing = i;
      }
    }
    for (var i = 0; i < previous.length; i++) {
      if (i != next && i != outgoing) previous[i] = (opacity: 0.0, offset: 0.0);
    }
    _direction = next > _target ? 1 : -1;
    _target = next;
    _from = previous;
    _transition.forward(from: 0);
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.selectedIndex;
    final rtl = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return DoubleBackToExit(
      enabled: index == 0,
      builder: (context, _) => PopScope<Object?>(
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && index != 0) widget.onSelect(0);
        },
        child: Scaffold(
          body: AnimatedBuilder(
            animation: _transition,
            builder: (context, _) => Stack(
              fit: StackFit.expand,
              children: [
                for (var i = 0; i < 3; i++)
                  _pageLayer(i, active: i == index, rtl: rtl),
              ],
            ),
          ),
          bottomNavigationBar: _ExpressiveBottomDock(
            index: index,
            onSelect: widget.onSelect,
            chat: widget.chat,
          ),
        ),
      ),
    );
  }

  Widget _pageLayer(int i, {required bool active, required int rtl}) {
    final frame = _frame(i);
    return Offstage(
      offstage: !active && frame.opacity <= 0,
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(
            excluding: !active,
            child: TickerMode(
              enabled: active,
              child: Opacity(
                key: ValueKey('home-page-opacity-$i'),
                opacity: frame.opacity,
                alwaysIncludeSemantics: active,
                child: Transform.translate(
                  offset: Offset(rtl * frame.offset, 0),
                  child: RepaintBoundary(child: widget.pages[i]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpressiveBottomDock extends StatefulWidget {
  const _ExpressiveBottomDock({
    required this.index,
    required this.onSelect,
    this.chat,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final AiChatController? chat;

  @override
  State<_ExpressiveBottomDock> createState() => _ExpressiveBottomDockState();
}

class _ExpressiveBottomDockState extends State<_ExpressiveBottomDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  void _retarget({required bool reduce}) => ExpressiveMotion.move(
    _position,
    widget.index.toDouble(),
    reduceMotion: reduce,
    profile: ExpressiveMotion.quickSpring,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ExpressiveMotion.reduce(context)) _retarget(reduce: true);
  }

  @override
  void didUpdateWidget(_ExpressiveBottomDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _retarget(reduce: ExpressiveMotion.reduce(context));
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  static const _targetMinWidth = 48.0;
  static const _iconMarkHeight = 32.0;
  static const _iconMarkWidth = 54.0;

  // Stick to an even rhythm whenever labels fit. At narrow, large-text
  // widths, give a long translation the room it needs without shrinking the
  // letters or stealing the minimum hit area from its neighbors.
  List<double> _cellWidths(
    BuildContext context,
    double width,
    List<String> labels,
    TextStyle style,
    double labelInset,
  ) {
    final equal = width / labels.length;
    final preferred = [
      for (final label in labels)
        _labelWidth(context, label, style) + labelInset * 2,
    ];
    if (equal <= _targetMinWidth || preferred.every((w) => w <= equal)) {
      return List.filled(labels.length, equal);
    }

    final minimums = [
      for (final item in preferred) math.max(_targetMinWidth, item),
    ];
    final desired = minimums.reduce((a, b) => a + b);
    if (desired <= width) {
      final extra = (width - desired) / labels.length;
      return [for (final item in minimums) item + extra];
    }
    // Extremely large system text can wrap. Keep the 48dp target, and use
    // proportional space rather than clipping or capping the text scaler.
    final widthAboveTargets = width - _targetMinWidth * labels.length;
    final desiredAboveTargets = desired - _targetMinWidth * labels.length;
    return [
      for (final item in minimums)
        _targetMinWidth +
            (item - _targetMinWidth) * widthAboveTargets / desiredAboveTargets,
    ];
  }

  double _labelWidth(BuildContext context, String label, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      locale: Localizations.maybeLocaleOf(context),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // Round up to leave enough room for shaping at fractional pixel ratios.
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final labelStyle =
        (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          fontWeight: FontWeight.w600,
        );
    final tabs = [
      (getLocalText.s('Home'), Icons.home_outlined, Icons.home_rounded),
      (getLocalText.s('Servers'), Icons.dns_outlined, Icons.dns_rounded),
      (
        getLocalText.s('Settings'),
        Icons.settings_outlined,
        Icons.settings_rounded,
      ),
    ];
    final compact =
        MediaQuery.sizeOf(context).width < 360 &&
        MediaQuery.textScalerOf(context).scale(12) > 16;
    final inset = compact ? 6.0 : 16.0;
    final labelInset = compact ? 3.0 : 6.0;
    return ColoredBox(
      color: cs.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(inset, 4, inset, 8),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Material(
                key: const ValueKey('home-floating-dock'),
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: LayoutBuilder(
                    builder: (context, limits) {
                      final widths = _cellWidths(
                        context,
                        limits.maxWidth,
                        [for (final tab in tabs) tab.$1],
                        labelStyle,
                        labelInset,
                      );
                      var left = 0.0;
                      final centers = <double>[];
                      for (final width in widths) {
                        centers.add(left + width / 2);
                        left += width;
                      }
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: _position,
                                child: DecoratedBox(
                                  key: const ValueKey('home-dock-active-pill'),
                                  decoration: BoxDecoration(
                                    color: cs.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                builder: (context, child) {
                                  final last = centers.length - 1;
                                  final position = _position.value
                                      .clamp(0.0, last.toDouble())
                                      .toDouble();
                                  final from = position.floor();
                                  final center = lerpDouble(
                                    centers[from],
                                    centers[math.min(from + 1, last)],
                                    position - from,
                                  )!;
                                  final stretch =
                                      (_position.velocity.abs() * .55).clamp(
                                        0.0,
                                        6.0,
                                      );
                                  final width = math.min(
                                    limits.maxWidth,
                                    _iconMarkWidth + stretch,
                                  );
                                  return Stack(
                                    children: [
                                      PositionedDirectional(
                                        top: 0,
                                        start: (center - width / 2)
                                            .clamp(0.0, limits.maxWidth - width)
                                            .toDouble(),
                                        width: width,
                                        height: _iconMarkHeight,
                                        child: child!,
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                          // The indicator alone rebuilds on spring ticks. All
                          // destinations retain fixed hit areas, keyboard focus
                          // and their unread/semantic state as it moves.
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < tabs.length; i++)
                                  SizedBox(
                                    width: widths[i],
                                    child: _destination(
                                      context,
                                      i,
                                      tabs[i].$1,
                                      tabs[i].$2,
                                      tabs[i].$3,
                                      labelInset: labelInset,
                                      labelStyle: labelStyle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    int destination,
    String label,
    IconData inactive,
    IconData active, {
    required double labelInset,
    required TextStyle labelStyle,
  }) {
    final cs = Theme.of(context).colorScheme;
    final selected = widget.index == destination;
    final icon = Icon(
      selected ? active : inactive,
      color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
      size: 22,
    );
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      child: ExpressivePressable(
        key: ValueKey('home-tab-$destination'),
        onTap: () => widget.onSelect(destination),
        enableFeedback: false, // HomeScreen already supplies selection haptics.
        splashFactory: NoSplash.splashFactory,
        borderRadius: BorderRadius.circular(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: EdgeInsets.fromLTRB(labelInset, 0, labelInset, 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _iconMarkHeight,
                  child: Center(
                    child: destination == 2
                        ? UnreadChatBadge(chat: widget.chat, child: icon)
                        : icon,
                  ),
                ),
                const SizedBox(height: 3),
                ExcludeSemantics(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: labelStyle.copyWith(
                      color: selected ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
