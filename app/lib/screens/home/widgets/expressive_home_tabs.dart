import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../models/theme_appearance.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/ai_chat/chat_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../widgets/double_back_to_exit.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'unread_chat_badge.dart';

/// The sole top-level navigator. All opened pages remain mounted while the
/// previous page fades out; only the selected destination accepts input,
/// exposes semantics/focus or runs tickers.
class ExpressiveHomeTabs extends StatefulWidget {
  const ExpressiveHomeTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.pages,
    this.chat,
  }) : assert(pages.length == 3 || pages.length == 4),
       assert(selectedIndex >= 0 && selectedIndex < pages.length);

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
  double _energy = 1;
  Curve _spatialCurve = ExpressiveMotion.spatialCurve;

  List<_PageFrame> _restFrames(int target) => [
    for (var i = 0; i < widget.pages.length; i++)
      (opacity: i == target ? 1.0 : 0.0, offset: 0.0),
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
      final spatial = _spatialCurve.transform(t);
      return (
        opacity: lerpDouble(start.opacity, 1, effect)!,
        offset: lerpDouble(
          start.opacity > 0 ? start.offset : 12 * _direction * _energy,
          0,
          spatial,
        )!,
      );
    }
    final t = (p / .42).clamp(0.0, 1.0);
    final effect = ExpressiveMotion.effectsCurve.transform(t);
    final spatial = _spatialCurve.transform(t);
    return (
      opacity: start.opacity * (1 - effect),
      offset: start.offset - 8 * _direction * spatial * _energy,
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
    _energy = ExpressiveMotion.intensity(context, ThemeMotionGroup.nav);
    _spatialCurve = ExpressiveMotion.spatialCurveFor(
      context,
      ThemeMotionGroup.nav,
    );
    _transition.duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
      group: ThemeMotionGroup.nav,
    );
    if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav)) _snap();
  }

  @override
  void didUpdateWidget(ExpressiveHomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    if (ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav)) {
      _snap();
      return;
    }
    final previous = [for (var i = 0; i < widget.pages.length; i++) _frame(i)];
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
                for (var i = 0; i < widget.pages.length; i++)
                  _pageLayer(i, active: i == index, rtl: rtl),
              ],
            ),
          ),
          bottomNavigationBar: ExpressiveBottomDock(
            index: index,
            onSelect: widget.onSelect,
            chat: widget.chat,
            includeRoutes: widget.pages.length == 4,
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

/// Real dock renderer shared by Home and Theme Studio. The pure preview
/// disables the unread badge, so no application controller is mounted there.
class ExpressiveBottomDock extends StatefulWidget {
  const ExpressiveBottomDock({
    super.key,
    required this.index,
    required this.onSelect,
    this.chat,
    this.showUnreadBadge = true,
    this.includeRoutes = false,
  }) : assert(index >= 0 && index < (includeRoutes ? 4 : 3));

  final int index;
  final ValueChanged<int> onSelect;
  final AiChatController? chat;
  final bool showUnreadBadge;
  final bool includeRoutes;

  @override
  State<ExpressiveBottomDock> createState() => _ExpressiveBottomDockState();
}

class _ExpressiveBottomDockState extends State<ExpressiveBottomDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  ThemeMotion? _motionMode;
  ThemeMotionCustomization? _navOverride;

  bool _indicatorCanTravel() {
    final theme = Theme.of(context);
    if (theme.extension<ExpressiveThemeExtension>() == null) return true;
    final cs = theme.colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final dock = Color.alphaBlend(
      style.cardSurface(cs, cs.surfaceContainerHigh),
      cs.surface,
    );
    return [cs.onSurface, cs.onSurfaceVariant, cs.onPrimaryContainer].any(
      (ink) =>
          ExpressiveMotion.contrastRatio(ink, dock) >= 3 &&
          ExpressiveMotion.contrastRatio(ink, cs.primaryContainer) >= 3,
    );
  }

  void _retarget({required bool reduce}) => ExpressiveMotion.move(
    _position,
    widget.index.toDouble(),
    // Without a common ink, a travelling indicator could bisect a glyph.
    // Change the role atomically on that custom palette instead.
    reduceMotion: reduce || !_indicatorCanTravel(),
    motionContext: context,
    group: ThemeMotionGroup.nav,
    profile: ExpressiveMotion.quickSpring,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = ExpressiveMotion.modeOf(context);
    if (!_indicatorCanTravel() && _position.isAnimating) {
      _retarget(reduce: true);
    }
    final nav = ExpressiveThemeExtension.of(
      context,
    ).motion(ThemeMotionGroup.nav);
    if (mode != _motionMode || nav != _navOverride) {
      _motionMode = mode;
      _navOverride = nav;
      final reduce = ExpressiveMotion.reduce(
        context,
        group: ThemeMotionGroup.nav,
      );
      if (reduce || _position.isAnimating) _retarget(reduce: reduce);
    }
  }

  @override
  void didUpdateWidget(ExpressiveBottomDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index ||
        oldWidget.includeRoutes != widget.includeRoutes) {
      _retarget(
        reduce: ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav),
      );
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

  // Keep the original three fixed zones whenever the real labels fit.
  // If they cannot all fit, use equal icon-only cells and one full-width
  // selected caption below them. Never split the canonical navigation word.
  ({List<double> widths, bool compactCaption}) _cellWidths(
    BuildContext context,
    double width,
    List<String> labels,
    TextStyle style,
    double labelInset,
  ) {
    final equal = width / labels.length;
    final preferred = [
      for (final label in labels)
        math.max(
          _targetMinWidth,
          _labelWidth(context, label, style) + labelInset * 2,
        ),
    ];
    final desired = preferred.reduce((a, b) => a + b);
    if (desired > width) {
      return (widths: List.filled(labels.length, equal), compactCaption: true);
    }
    if (preferred.every((w) => w <= equal)) {
      return (widths: List.filled(labels.length, equal), compactCaption: false);
    }
    final extra = (width - desired) / labels.length;
    return (
      widths: [for (final item in preferred) item + extra],
      compactCaption: false,
    );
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
    final style = ExpressiveThemeExtension.of(context);
    final labelStyle =
        (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          fontWeight: style.weight(FontWeight.w600),
        );
    final markWidth = style.appearance.dock == ThemeDock.compactIndicator
        ? 36.0
        : _iconMarkWidth;
    final tabs = [
      (
        getLocalText.s('Home'),
        Icons.home_outlined,
        Icons.home_rounded,
        ThemeLabelId.navHome,
      ),
      (
        getLocalText.s('Servers'),
        Icons.dns_outlined,
        Icons.dns_rounded,
        ThemeLabelId.navServers,
      ),
      if (widget.includeRoutes)
        (
          getLocalText.s('Routes'),
          Icons.alt_route_outlined,
          Icons.alt_route_rounded,
          ThemeLabelId.navRoutes,
        ),
      (
        getLocalText.s('Settings'),
        Icons.settings_outlined,
        Icons.settings_rounded,
        ThemeLabelId.navSettings,
      ),
    ];
    final compact =
        MediaQuery.sizeOf(context).width < 360 &&
        MediaQuery.textScalerOf(context).scale(12) > 16;
    final inset = compact
        ? style.spacing(6, max: 6)
        : style.spacing(16, max: 20);
    final labelInset = compact
        ? style.spacing(3, max: 3)
        : style.spacing(6, max: 8);
    final dockPadding =
        style.component(ThemeComponentId.dockSurface)?.paddingDp == null
        ? 4.0
        : style.padding(
            4,
            max: compact ? 8 : 24,
            component: ThemeComponentId.dockSurface,
          );
    final navIntensity = ExpressiveMotion.intensity(
      context,
      ThemeMotionGroup.nav,
    );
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
                color: style.cardSurface(cs, cs.surfaceContainerHigh),
                borderRadius: style.radius(
                  BorderRadius.circular(28),
                  component: ThemeComponentId.dockSurface,
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: EdgeInsets.all(dockPadding),
                  child: LayoutBuilder(
                    builder: (context, limits) {
                      final layout = _cellWidths(
                        context,
                        limits.maxWidth,
                        [for (final tab in tabs) tab.$1],
                        labelStyle,
                        labelInset,
                      );
                      final widths = layout.widths;
                      final compactCaption = layout.compactCaption;
                      final selected = tabs[widget.index];
                      final captionWidth = limits.maxWidth - labelInset * 2;
                      final caption = style.labelForWidth(
                        context,
                        selected.$4,
                        selected.$1,
                        labelStyle,
                        captionWidth,
                        maxLines: 1,
                      );
                      // Reserve one line for whichever canonical or
                      // user-localized glyphs are selected. Mixed CJK/Latin
                      // fallback fonts can have different vertical metrics.
                      var captionHeight = 0.0;
                      if (compactCaption) {
                        for (final tab in tabs) {
                          final candidate = style.labelForWidth(
                            context,
                            tab.$4,
                            tab.$1,
                            labelStyle,
                            captionWidth,
                            maxLines: 1,
                          );
                          final painter = TextPainter(
                            text: TextSpan(text: candidate, style: labelStyle),
                            textDirection: Directionality.of(context),
                            textScaler: MediaQuery.textScalerOf(context),
                            locale: Localizations.maybeLocaleOf(context),
                            maxLines: 1,
                          )..layout(maxWidth: math.max(0, captionWidth));
                          captionHeight = math.max(
                            captionHeight,
                            painter.height,
                          );
                          painter.dispose();
                        }
                      }
                      final showCaption =
                          compactCaption &&
                          ExpressiveThemeExtension.labelFits(
                            context,
                            caption,
                            labelStyle,
                            captionWidth,
                            maxLines: 1,
                          );
                      var left = 0.0;
                      final centers = <double>[];
                      for (final width in widths) {
                        centers.add(left + width / 2);
                        left += width;
                      }
                      final iconRow = Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: _position,
                                builder: (context, _) {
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
                                      ExpressiveMotion.decorative(
                                        context,
                                        group: ThemeMotionGroup.nav,
                                      )
                                      ? (_position.velocity.abs() *
                                                .55 *
                                                navIntensity)
                                            .clamp(0.0, 6.0)
                                      : 0.0;
                                  final width = math.min(
                                    widths[math.min(position.round(), last)],
                                    markWidth + stretch,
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
                                        child: DecoratedBox(
                                          key: const ValueKey(
                                            'home-dock-active-pill',
                                          ),
                                          decoration: BoxDecoration(
                                            color: cs.primaryContainer,
                                            // Opens slightly during travel; the
                                            // selected resting mark is a pill.
                                            borderRadius: BorderRadius.circular(
                                              (style
                                                          .component(
                                                            ThemeComponentId
                                                                .dockIndicator,
                                                          )
                                                          ?.cornerRadiusDp
                                                          ?.toDouble() ??
                                                      _iconMarkHeight / 2) -
                                                  stretch / 3,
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
                                      displayLabel: compactCaption
                                          ? null
                                          : style.labelForWidth(
                                              context,
                                              tabs[i].$4,
                                              tabs[i].$1,
                                              labelStyle,
                                              widths[i] - labelInset * 2,
                                              maxLines: 2,
                                            ),
                                      labelInset: labelInset,
                                      labelStyle: labelStyle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                      if (!compactCaption) return iconRow;
                      // The caption can span the whole dock while the
                      // spring's icon centers and all three click targets
                      // stay fixed. Preserve the line budget even for a
                      // pathological caption that cannot fit.
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          iconRow,
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: labelInset,
                            ),
                            child: SizedBox(
                              height: captionHeight,
                              child: showCaption
                                  ? Align(
                                      alignment: AlignmentDirectional(
                                        2.0 * widget.index / (tabs.length - 1) -
                                            1.0,
                                        0,
                                      ),
                                      child: ExcludeSemantics(
                                        child: Text(
                                          caption,
                                          maxLines: 1,
                                          textAlign: TextAlign.center,
                                          style: labelStyle.copyWith(
                                            color: cs.onSurface,
                                          ),
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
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
    required String? displayLabel,
    required double labelInset,
    required TextStyle labelStyle,
  }) {
    final cs = Theme.of(context).colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final selected = widget.index == destination;
    final icon = AnimatedBuilder(
      animation: _position,
      builder: (context, _) {
        final distance = (_position.value - destination).abs();
        final proximity = (1 - distance / .42).clamp(0.0, 1.0);
        final energy = (_position.velocity.abs() / 5).clamp(0.0, 1.0);
        final scale =
            selected &&
                _position.isAnimating &&
                ExpressiveMotion.decorative(
                  context,
                  group: ThemeMotionGroup.nav,
                )
            ? 1 +
                  .055 *
                      proximity *
                      energy *
                      ExpressiveMotion.intensity(context, ThemeMotionGroup.nav)
            : 1.0;
        final preferred = selected
            ? cs.onPrimaryContainer
            : cs.onSurfaceVariant;
        var ink = preferred;
        if (_position.isAnimating) {
          // The pill may cross an icon during a rapid reversal. Keep that
          // glyph readable over both actual surfaces during the flight.
          for (final candidate in [
            preferred,
            cs.onSurface,
            cs.onPrimaryContainer,
          ]) {
            if (ExpressiveMotion.contrastRatio(
                      candidate,
                      Color.alphaBlend(
                        style.cardSurface(cs, cs.surfaceContainerHigh),
                        cs.surface,
                      ),
                    ) >=
                    3 &&
                ExpressiveMotion.contrastRatio(
                      candidate,
                      cs.primaryContainer,
                    ) >=
                    3) {
              ink = candidate;
              break;
            }
          }
        }
        return Transform.scale(
          key: ValueKey('home-dock-icon-$destination'),
          scale: scale,
          transformHitTests: false,
          child: Icon(selected ? active : inactive, color: ink, size: 22),
        );
      },
    );
    final destinationButton = Semantics(
      button: true,
      label: label,
      selected: selected,
      child: ExpressivePressable(
        key: ValueKey('home-tab-$destination'),
        onTap: () {
          if (!selected) widget.onSelect(destination);
        },
        enableFeedback: false, // HomeScreen already supplies selection haptics.
        splashFactory: NoSplash.splashFactory,
        borderRadius: BorderRadius.circular(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: style.rowMinHeight(displayLabel == null ? 48 : 56),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              labelInset,
              0,
              labelInset,
              style.spacing(5, max: 7),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _iconMarkHeight,
                  child: Center(
                    child:
                        destination == (widget.includeRoutes ? 3 : 2) &&
                            widget.showUnreadBadge
                        ? UnreadChatBadge(chat: widget.chat, child: icon)
                        : icon,
                  ),
                ),
                if (displayLabel != null) ...[
                  SizedBox(
                    height: style.spacing(
                      3,
                      component: ThemeComponentId.dockSurface,
                    ),
                  ),
                  ExcludeSemantics(
                    child: Text(
                      displayLabel,
                      textAlign: TextAlign.center,
                      style: labelStyle.copyWith(
                        color: selected ? cs.onSurface : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return displayLabel == null
        ? Tooltip(
            message: label,
            excludeFromSemantics: true,
            enableFeedback: false,
            child: destinationButton,
          )
        : destinationButton;
  }
}
