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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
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
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(32),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) => Stack(
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: LayoutBuilder(
                              builder: (context, limits) {
                                final cell = limits.maxWidth / 3;
                                final position = _position.value.clamp(
                                  0.0,
                                  2.0,
                                );
                                final stretch = (_position.velocity.abs() * 1.2)
                                    .clamp(0.0, 10.0);
                                final width = math.min(
                                  limits.maxWidth,
                                  cell - 4 + stretch,
                                );
                                final start =
                                    (cell * (position + .5) - width / 2).clamp(
                                      0.0,
                                      limits.maxWidth - width,
                                    );
                                return Stack(
                                  children: [
                                    PositionedDirectional(
                                      start: start,
                                      top: 0,
                                      bottom: 0,
                                      width: width,
                                      child: DecoratedBox(
                                        key: const ValueKey(
                                          'home-dock-active-pill',
                                        ),
                                        decoration: BoxDecoration(
                                          color: cs.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            28,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < tabs.length; i++)
                              Expanded(
                                child: _destination(
                                  context,
                                  i,
                                  tabs[i].$1,
                                  tabs[i].$2,
                                  tabs[i].$3,
                                  compact: compact,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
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
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final selected = widget.index == destination;
    final amount = (1 - (_position.value - destination).abs()).clamp(0.0, 1.0);
    final tone = Color.lerp(cs.onSurfaceVariant, cs.onPrimaryContainer, amount);
    final icon = Transform.scale(
      scale: .94 + .06 * amount,
      child: Icon(selected ? active : inactive, color: tone, size: 24),
    );
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      child: ExpressivePressable(
        key: ValueKey('home-tab-$destination'),
        onTap: () => widget.onSelect(destination),
        enableFeedback: false, // HomeScreen already supplies selection haptics.
        // The entire active capsule and physical press response are the dock's
        // feedback; multiple expanding ink splashes obscure rapid selection.
        splashFactory: NoSplash.splashFactory,
        borderRadius: BorderRadius.circular(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 4 : 7,
              vertical: 6,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 24,
                  child: Center(
                    child: destination == 2
                        ? UnreadChatBadge(chat: widget.chat, child: icon)
                        : icon,
                  ),
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.lerp(
                          FontWeight.w500,
                          FontWeight.w600,
                          amount,
                        ),
                        color: tone,
                      ),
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
