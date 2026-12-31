import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../models/theme_appearance.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/ai_chat/chat_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/client_design.dart';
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
  final _pagePointers = <int, int>{};

  void _cancelPagePointers(int page) {
    final pointers = _pagePointers.entries
        .where((entry) => entry.value == page)
        .map((entry) => entry.key)
        .toList();
    for (final pointer in pointers) {
      _pagePointers.remove(pointer);
      GestureBinding.instance.cancelPointer(pointer);
    }
  }

  void _select(int next) {
    if (next != widget.selectedIndex) {
      // IgnorePointer only blocks NEW hit tests. Cancel recognizers that
      // already won or joined the arena on the old page, including a
      // long press whose deadline can expire before the next build.
      _cancelPagePointers(widget.selectedIndex);
    }
    widget.onSelect(next);
  }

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
    _cancelPagePointers(oldWidget.selectedIndex);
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
          if (!didPop && index != 0) _select(0);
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
            onSelect: _select,
            chat: widget.chat,
            includeRoutes: widget.pages.length == 4,
          ),
        ),
      ),
    );
  }

  Widget _pageLayer(int i, {required bool active, required int rtl}) {
    final frame = _frame(i);
    // Keep selection and the dock semantics immediate, but don't activate
    // controls on text that is not yet legible during the fade-through.
    final interactive = active && frame.opacity >= .5;
    return Offstage(
      offstage: !active && frame.opacity <= 0,
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(
            excluding: !interactive,
            child: TickerMode(
              enabled: active,
              child: Opacity(
                key: ValueKey('home-page-opacity-$i'),
                opacity: frame.opacity,
                alwaysIncludeSemantics: active,
                child: Transform.translate(
                  offset: Offset(rtl * frame.offset, 0),
                  child: RepaintBoundary(
                    child: Listener(
                      onPointerDown: (event) =>
                          _pagePointers[event.pointer] = i,
                      onPointerUp: (event) =>
                          _pagePointers.remove(event.pointer),
                      onPointerCancel: (event) =>
                          _pagePointers.remove(event.pointer),
                      child: widget.pages[i],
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

typedef _StationPose = ({
  // Leading-to-trailing center, normalized to the measured row width.
  double center,
  double width,
  double height,
  _StationContour contour,
});

class _ExpressiveBottomDockState extends State<ExpressiveBottomDock>
    with SingleTickerProviderStateMixin {
  // Visual selection is one continuous surface; logical selection remains
  // immediate, even while the plate crosses another destination.
  late final AnimationController _station = AnimationController(
    vsync: this,
    value: 1,
    duration: ExpressiveMotion.quickSpatial,
  );
  _StationPose? _from;
  _StationPose? _presented;
  ({
    ThemeMotion mode,
    ThemeMotionCustomization? motion,
    ThemeDock dock,
    int? radius,
    HomeDesign design,
  })?
  _motionTokens;

  bool _canMorph() =>
      !ExpressiveMotion.reduce(context, group: ThemeMotionGroup.nav) &&
      ExpressiveMotion.intensity(context, ThemeMotionGroup.nav) > 0 &&
      (_station.duration ?? Duration.zero) > Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final style = ExpressiveThemeExtension.of(context);
    final tokens = (
      mode: ExpressiveMotion.modeOf(context),
      motion: style.motion(ThemeMotionGroup.nav),
      dock: style.appearance.dock,
      radius: style.component(ThemeComponentId.dockIndicator)?.cornerRadiusDp,
      design: ClientDesign.of(context),
    );
    final designChanged =
        _motionTokens != null && _motionTokens!.design != tokens.design;
    final changed = _motionTokens != null && _motionTokens != tokens;
    _motionTokens = tokens;
    _station.duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
      group: ThemeMotionGroup.nav,
    );
    if (designChanged || !_canMorph()) {
      _from = null;
      if (_station.value != 1) _station.value = 1;
    } else if (changed && _station.value < 1 && _presented != null) {
      // Theme Studio can edit a curve, duration, intensity or footprint
      // while the preview is moving. Rebase only for a changed token;
      // ordinary inherited rebuilds must not restart the controller.
      _from = _presented;
      _station.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(ExpressiveBottomDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.includeRoutes != widget.includeRoutes) {
      // A three/four-destination change changes station identities, not
      // merely the selection. Never traverse the former topology.
      _from = null;
      _station.value = 1;
    } else if (oldWidget.index != widget.index) {
      if (_canMorph() && _presented != null) {
        // Use the last actually painted pose, including its current pinch
        // and contour. Rapid retargets cannot teleport or jump in size.
        _from = _presented;
        _station.forward(from: 0);
      } else {
        _from = null;
        _station.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _station.dispose();
    super.dispose();
  }

  static const _targetMinWidth = 48.0;
  static const _iconMarkHeight = 42.0;
  static const _iconMarkWidth = 44.0;
  static const _glyphSize = 24.0;
  static const _badgeSize = 8.0;

  _StationContour _restContour(
    HomeDesign design,
    double width,
    double height,
    double radius,
  ) => design.isLegacy
      ? _StationContour.destination(
          widget.index,
          includeRoutes: widget.includeRoutes,
          width: width,
          height: height,
          radius: radius,
        )
      : _StationContour.system(design, widget.index);

  _StationPose _stationPose(BuildContext context, _StationPose rest) {
    final progress = _station.value;
    final from = _from;
    if (progress >= 1 || from == null) return rest;
    final curve = ExpressiveMotion.spatialCurveFor(
      context,
      ThemeMotionGroup.nav,
      baseline: const Cubic(.32, .04, .20, 1),
    );
    // The marker arrives before its contour finishes unfolding. The
    // short landing morph makes the destination's shape itself readable,
    // instead of hiding the entire transformation in the travel.
    final positionT = curve.transform((progress / .70).clamp(0.0, 1.0));
    final depart = Curves.easeInOutCubic.transform(
      (progress / .34).clamp(0.0, 1.0),
    );
    final arrive = Curves.easeInOutCubic.transform(
      ((progress - .64) / .36).clamp(0.0, 1.0),
    );
    final intensity = ExpressiveMotion.intensity(
      context,
      ThemeMotionGroup.nav,
    ).clamp(0.0, 1.0);
    final pinch = depart * (1 - arrive) * intensity;
    final width = lerpDouble(from.width, rest.width, positionT)!;
    final height = lerpDouble(from.height, rest.height, positionT)!;
    // Keep a floor based on the resting size, not multiplied on every
    // rapid retarget. The sampled contour is also the next origin.
    final pinchedWidth = lerpDouble(
      width,
      math.min(width, rest.width * .78),
      pinch,
    )!;
    final pinchedHeight = lerpDouble(
      height,
      math.min(height, rest.height * .76),
      pinch,
    )!;
    final neutral = _StationContour.lerp(
      _StationContour.lerp(from.contour, rest.contour, .5),
      _StationContour.circle,
      intensity,
    );
    final contour = progress < .34
        ? _StationContour.lerp(from.contour, neutral, depart)
        : _StationContour.lerp(neutral, rest.contour, arrive);
    return (
      center: lerpDouble(from.center, rest.center, positionT)!,
      width: pinchedWidth,
      height: pinchedHeight,
      contour: contour,
    );
  }

  // Prefer the scheme's paired ink and never interpolate across a polarity
  // change. An imported custom palette can have a nonstandard role pair.
  Color _readableInk(Color preferred, Color background) {
    if (ExpressiveMotion.contrastRatio(preferred, background) >= 4.5) {
      return preferred;
    }
    return ExpressiveMotion.contrastRatio(Colors.black, background) >=
            ExpressiveMotion.contrastRatio(Colors.white, background)
        ? Colors.black
        : Colors.white;
  }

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
    final design = ClientDesign.of(context);
    final legacy = design.isLegacy;
    // Keep the accepted navigation actions, but give each design a
    // different indicator system rather than just resizing Station.
    final (markWidth, markHeight) = switch (design) {
      HomeDesign.standard || HomeDesign.signal => (
        style.appearance.dock == ThemeDock.compactIndicator
            ? 36.0
            : _iconMarkWidth,
        _iconMarkHeight,
      ),
      HomeDesign.editorial => (48.0, 3.0),
      HomeDesign.compact => (38.0, 32.0),
      HomeDesign.instrument => (44.0, 32.0),
      HomeDesign.mosaic => (50.0, 34.0),
      HomeDesign.prism => (46.0, 36.0),
      HomeDesign.obsidian => (40.0, 30.0),
    };
    final atlasRule = design == HomeDesign.editorial;
    final glyphHeight = atlasRule ? 42.0 : markHeight;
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
    final inset = legacy
        ? (compact ? style.spacing(6, max: 6) : style.spacing(16, max: 20))
        : switch (design) {
            HomeDesign.editorial || HomeDesign.obsidian => 4.0,
            HomeDesign.compact => 6.0,
            HomeDesign.instrument => 8.0,
            HomeDesign.mosaic => 10.0,
            _ => 8.0,
          };
    final labelInset = compact
        ? style.spacing(3, max: 3)
        : legacy
        ? style.spacing(6, max: 8)
        : 4.0;
    final dockPadding = legacy
        ? (style.component(ThemeComponentId.dockSurface)?.paddingDp == null
              ? 4.0
              : style.padding(
                  4,
                  max: compact ? 8 : 24,
                  component: ThemeComponentId.dockSurface,
                ))
        : switch (design) {
            HomeDesign.editorial || HomeDesign.obsidian => 1.0,
            HomeDesign.compact => 2.0,
            HomeDesign.instrument => 5.0,
            HomeDesign.mosaic => 3.0,
            _ => 4.0,
          };
    final floatInset = switch (design) {
      HomeDesign.instrument => 12.0,
      HomeDesign.mosaic => 16.0,
      HomeDesign.prism => 10.0,
      _ => 0.0,
    };
    final flush = !legacy && floatInset == 0;
    final dockSurface = style.cardSurface(cs, switch (design) {
      HomeDesign.editorial || HomeDesign.obsidian => cs.surface,
      HomeDesign.compact => cs.surfaceContainerLow,
      HomeDesign.mosaic => cs.surfaceContainer,
      _ => cs.surfaceContainerHigh,
    });
    final composite = Color.alphaBlend(dockSurface, cs.surface);
    final radius = legacy
        ? style.radius(
            const BorderRadius.vertical(top: Radius.circular(24)),
            component: ThemeComponentId.dockSurface,
          )
        : switch (design) {
            HomeDesign.instrument => BorderRadius.circular(14),
            HomeDesign.mosaic => BorderRadius.circular(28),
            HomeDesign.prism => BorderRadius.circular(22),
            _ => BorderRadius.zero,
          };
    final dock = ColoredBox(
      color: cs.surface,
      child: Material(
        key: const ValueKey('home-floating-dock'),
        color: dockSurface,
        borderRadius: design == HomeDesign.instrument ? null : radius,
        shape: design == HomeDesign.instrument
            ? RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: cs.outlineVariant),
              )
            : null,
        clipBehavior: Clip.antiAlias,
        // Floating systems leave the safe system bottom area on the parent
        // surface. The two legacy systems keep their original edge attachment.
        child: SafeArea(
          top: false,
          bottom: floatInset == 0,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: LayoutBuilder(
                builder: (context, outerLimits) {
                  final horizontal = math.min(
                    inset + dockPadding,
                    math.max(
                      0.0,
                      (outerLimits.maxWidth - _targetMinWidth * tabs.length) /
                          2,
                    ),
                  );
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      dockPadding + (legacy ? 4 : 2),
                      horizontal,
                      dockPadding + (legacy ? 4 : 2),
                    ),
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
                              text: TextSpan(
                                text: candidate,
                                style: labelStyle,
                              ),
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
                        final rowWidth = widths.fold<double>(
                          0,
                          (a, b) => a + b,
                        );
                        final direction = Directionality.of(context);
                        final centers = <double>[];
                        var leading = 0.0;
                        for (final width in widths) {
                          centers.add(leading + width / 2);
                          leading += width;
                        }
                        double physicalCenter(double leadingCenter) =>
                            direction == TextDirection.ltr
                            ? leadingCenter
                            : rowWidth - leadingCenter;
                        final radius =
                            style
                                .component(ThemeComponentId.dockIndicator)
                                ?.cornerRadiusDp
                                ?.toDouble() ??
                            16;
                        final rest = (
                          center: rowWidth == 0
                              ? .5
                              : centers[widget.index] / rowWidth,
                          width: math.min(markWidth, widths[widget.index]),
                          height: markHeight,
                          contour: _restContour(
                            design,
                            math.min(markWidth, widths[widget.index]),
                            markHeight,
                            radius,
                          ),
                        );
                        final displayLabels = [
                          for (var i = 0; i < tabs.length; i++)
                            compactCaption
                                ? null
                                : style.labelForWidth(
                                    context,
                                    tabs[i].$4,
                                    tabs[i].$1,
                                    labelStyle,
                                    widths[i] - labelInset * 2,
                                    maxLines: 2,
                                  ),
                        ];
                        final iconRow = AnimatedBuilder(
                          animation: _station,
                          builder: (context, _) {
                            final pose = _stationPose(context, rest);
                            final width = math.min(pose.width, rowWidth);
                            final center = physicalCenter(
                              pose.center * rowWidth,
                            ).clamp(width / 2, rowWidth - width / 2);
                            _presented = pose;
                            final bounds = Rect.fromCenter(
                              center: Offset(
                                center,
                                atlasRule ? 1.5 : markHeight / 2,
                              ),
                              width: width,
                              height: pose.height,
                            );
                            final shape = _StationShapeBorder(pose.contour);
                            // The identical cubic contour drives paint and
                            // overlapping glyph ink, including concave petals.
                            final plate = shape.getOuterPath(bounds);
                            final plateBounds = plate.getBounds();
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fromRect(
                                  rect: bounds,
                                  child: ExcludeSemantics(
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        key: const ValueKey(
                                          'home-dock-active-pill',
                                        ),
                                        decoration: ShapeDecoration(
                                          color: cs.primary,
                                          shape: shape,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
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
                                            glyphCenter: Offset(
                                              physicalCenter(centers[i]),
                                              glyphHeight / 2,
                                            ),
                                            markHeight: glyphHeight,
                                            legacy: legacy,
                                            plate: plate,
                                            plateBounds: plateBounds,
                                            background: composite,
                                            displayLabel: displayLabels[i],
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
                        );
                        if (!compactCaption) return iconRow;
                        // The caption can span the whole dock while the
                        // station centers and all click targets stay fixed.
                        // Reserve the budget even for an oversized caption.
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
                                          2.0 *
                                                  widget.index /
                                                  (tabs.length - 1) -
                                              1.0,
                                          0,
                                        ),
                                        child: ExcludeSemantics(
                                          child: Text(
                                            caption,
                                            maxLines: 1,
                                            textAlign: TextAlign.center,
                                            style: labelStyle.copyWith(
                                              color: _readableInk(
                                                cs.onSurface,
                                                composite,
                                              ),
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
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    return ColoredBox(
      color: cs.surface,
      child: floatInset == 0
          ? (flush
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: cs.outlineVariant,
                      ),
                      dock,
                    ],
                  )
                : dock)
          : SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, limits) {
                  final margin = math.min(
                    floatInset,
                    math.max(
                      0.0,
                      (limits.maxWidth - _targetMinWidth * tabs.length) / 2,
                    ),
                  );
                  return Padding(
                    padding: EdgeInsets.fromLTRB(margin, 4, margin, 6),
                    child: dock,
                  );
                },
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
    required Offset glyphCenter,
    required double markHeight,
    required bool legacy,
    required Path plate,
    required Rect plateBounds,
    required Color background,
    required double labelInset,
    required TextStyle labelStyle,
  }) {
    final cs = Theme.of(context).colorScheme;
    final style = ExpressiveThemeExtension.of(context);
    final selected = widget.index == destination;
    final onPlate = _readableInk(cs.onPrimary, cs.primary);
    final offPlate = _readableInk(
      selected && ClientDesign.of(context) == HomeDesign.editorial
          ? cs.primary
          : cs.onSurfaceVariant,
      background,
    );
    final glyphRect = Rect.fromCenter(
      center: glyphCenter,
      width: _glyphSize,
      height: _glyphSize,
    );
    final overlap = plateBounds.overlaps(glyphRect);
    // Four corners alone do not prove full coverage for concave shapes.
    // Test the difference only after a cheap bounds/corner rejection.
    final fullyCovered =
        overlap &&
        plate.contains(glyphRect.topLeft) &&
        plate.contains(glyphRect.topRight) &&
        plate.contains(glyphRect.bottomLeft) &&
        plate.contains(glyphRect.bottomRight) &&
        Path.combine(
          PathOperation.difference,
          Path()..addRect(glyphRect),
          plate,
        ).getBounds().isEmpty;
    final partial = overlap && !fullyCovered;
    final glyphData = selected ? active : inactive;
    final baseGlyph = Icon(
      glyphData,
      key: ValueKey('home-dock-icon-$destination'),
      color: fullyCovered ? onPlate : offPlate,
      size: _glyphSize,
      applyTextScaling: false,
    );
    final Widget glyph = partial
        ? Stack(
            alignment: Alignment.center,
            children: [
              baseGlyph,
              // Repaint identical strokes only where the actual plate is
              // underneath. A partially covered icon cannot use one ink
              // for two contrasting backgrounds. This visual overlay is
              // neither a second semantic destination nor a hit target.
              Positioned.fill(
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: ClipPath(
                      clipper: _StationInkClipper(
                        plate.shift(-glyphRect.topLeft),
                      ),
                      child: Icon(
                        glyphData,
                        color: onPlate,
                        size: _glyphSize,
                        applyTextScaling: false,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : baseGlyph;
    final badgeAlignment =
        (BadgeTheme.of(context).alignment ?? AlignmentDirectional.topEnd)
            .resolve(Directionality.of(context));
    // Label-less Material Badge lays out from the icon's top-start with
    // no label offset. Pick its ink using its actual physical dot center.
    final badgeCenter =
        glyphRect.topLeft +
        badgeAlignment.alongOffset(
          const Offset(_glyphSize - _badgeSize, _glyphSize),
        ) +
        const Offset(_badgeSize / 2, _badgeSize / 2);
    final badgeOnPlate = plate.contains(badgeCenter);
    final icon =
        destination == (widget.includeRoutes ? 3 : 2) && widget.showUnreadBadge
        ? UnreadChatBadge(
            chat: widget.chat,
            backgroundColor: badgeOnPlate
                ? onPlate
                : _readableInk(cs.primary, background),
            child: glyph,
          )
        : glyph;
    final destinationButton = Semantics(
      button: true,
      label: label,
      selected: selected,
      child: ExpressivePressable(
        key: ValueKey('home-tab-$destination'),
        onTap: () {
          if (!selected) widget.onSelect(destination);
        },
        // The navigation owner supplies exactly one accepted selection cue.
        enableFeedback: false,
        feedbackManagedByOwner: true,
        pressScale: 1,
        splashFactory: NoSplash.splashFactory,
        borderRadius: BorderRadius.circular(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(
              48.0,
              style.rowMinHeight(
                legacy
                    ? (displayLabel == null ? 56 : 64)
                    : (displayLabel == null ? 48 : 56),
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              labelInset,
              0,
              labelInset,
              legacy ? style.spacing(5, max: 7) : 3.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: markHeight,
                  child: Center(child: icon),
                ),
                if (displayLabel != null) ...[
                  SizedBox(
                    height: legacy
                        ? style.spacing(
                            4,
                            component: ThemeComponentId.dockSurface,
                          )
                        : 3.0,
                  ),
                  ExcludeSemantics(
                    child: Text(
                      displayLabel,
                      textAlign: TextAlign.center,
                      style: labelStyle.copyWith(
                        color: _readableInk(
                          selected ? cs.primary : cs.onSurfaceVariant,
                          background,
                        ),
                        fontWeight: style.weight(
                          selected ? FontWeight.w600 : FontWeight.w500,
                        ),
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

/// Clips the paired glyph ink to the actual painted station surface, in the
/// glyph's local coordinate system. The marker itself is drawn once.
class _StationInkClipper extends CustomClipper<Path> {
  const _StationInkClipper(this.plate);

  final Path plate;

  @override
  Path getClip(Size size) => plate;

  @override
  bool shouldReclip(covariant _StationInkClipper oldClipper) =>
      oldClipper.plate != plate;
}

/// Shared polar control samples. Every destination is star-shaped with the
/// same angular correspondence, so mixed contours remain closed and smooth
/// even after repeated interruption. Values are in the nominal plate ellipse;
/// only the contour changes, never the station's layout footprint.
class _StationContour {
  _StationContour(this.radii);

  static const _sampleCount = 64;
  static final _directions = List<Offset>.generate(_sampleCount, (i) {
    final angle = 2 * math.pi * i / _sampleCount;
    return Offset(math.cos(angle), math.sin(angle));
  }, growable: false);
  static final circle = _StationContour(
    List<double>.filled(_sampleCount, 1, growable: false),
  );

  final List<double> radii;

  factory _StationContour.destination(
    int index, {
    required bool includeRoutes,
    required double width,
    required double height,
    required double radius,
  }) {
    // All four families use the existing 12–16 radius token to adjust
    // softness (or capsule thickness/petal depth). No new wire values.
    final softness = ((radius - 12) / 4).clamp(0.0, 1.0);
    final exponent = index == 0
        ? lerpDouble(5.5, 4.2, softness)!
        : lerpDouble(1.48, 1.66, softness)!;
    final isRoutes = includeRoutes && index == 2;
    final capsuleHalfHeight =
        height *
        (width <= 36 ? .728 + softness * .026 : .733 + softness * .05) /
        2;
    final capsuleHalfStraight = math.max(0.0, width / 2 - capsuleHalfHeight);
    final petalDepth = lerpDouble(.125, .10, softness)!;
    return _StationContour(
      List<double>.generate(_sampleCount, (i) {
        final d = _directions[i];
        if (index == 0 || isRoutes) {
          // A superellipse above exponent 2 is a soft square; below 2
          // is a soft diamond. The four cardinal anchors remain fixed.
          return math
              .pow(
                math.pow(d.dx.abs(), exponent) + math.pow(d.dy.abs(), exponent),
                -1 / exponent,
              )
              .toDouble();
        }
        if (index == 1) {
          // Exact radial intersection with a horizontal capsule: first
          // consider the flat segment, otherwise the rounded endcap.
          final x = d.dx.abs() * width / 2;
          final y = d.dy.abs() * height / 2;
          if (y > 1e-8) {
            final flat = capsuleHalfHeight / y;
            if (flat * x <= capsuleHalfStraight) return flat;
          }
          final a = x * x + y * y;
          if (a == 0) return 1;
          final b = x * capsuleHalfStraight;
          final discriminant =
              b * b -
              a *
                  (capsuleHalfStraight * capsuleHalfStraight -
                      capsuleHalfHeight * capsuleHalfHeight);
          return (b + math.sqrt(math.max(0.0, discriminant))) / a;
        }
        // Eight rounded petals. Cardinal and diagonal peaks leave space
        // around the glyph; valleys between them identify Settings from
        // a generic circle. The same petal shape is naturally RTL-safe.
        final angle = 2 * math.pi * i / _sampleCount;
        return 1 - petalDepth * (1 - math.cos(8 * angle));
      }, growable: false),
    );
  }

  /// The new systems share the continuous marker's travel, not the old
  /// Station silhouette. Atlas is a ruled index, Panel is a compact
  /// instrument tile, and Forma alternates opposing soft corners.
  factory _StationContour.system(HomeDesign design, int index) {
    return _StationContour(
      List<double>.generate(_sampleCount, (i) {
        final d = _directions[i];
        final exponent = switch (design) {
          HomeDesign.editorial => 8.0,
          HomeDesign.instrument => index.isEven ? 4.5 : 3.5,
          HomeDesign.mosaic => (d.dx * d.dy >= 0) == index.isEven ? 2.0 : 4.0,
          _ => 2.0,
        };
        return math
            .pow(
              math.pow(d.dx.abs(), exponent) + math.pow(d.dy.abs(), exponent),
              -1 / exponent,
            )
            .toDouble();
      }, growable: false),
    );
  }

  static _StationContour lerp(_StationContour a, _StationContour b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    return _StationContour(
      List<double>.generate(
        _sampleCount,
        (i) => lerpDouble(a.radii[i], b.radii[i], t)!,
        growable: false,
      ),
    );
  }

  Path path(Rect bounds) {
    final path = Path();
    if (bounds.isEmpty) return path;
    final points = List<Offset>.generate(_sampleCount, (i) {
      final direction = _directions[i];
      final radial = radii[i];
      return bounds.center +
          Offset(
            direction.dx * radial * bounds.width / 2,
            direction.dy * radial * bounds.height / 2,
          );
    }, growable: false);
    Offset inside(Offset point) => Offset(
      point.dx.clamp(bounds.left, bounds.right),
      point.dy.clamp(bounds.top, bounds.bottom),
    );

    path.moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < _sampleCount; i++) {
      final previous = points[(i + _sampleCount - 1) % _sampleCount];
      final current = points[i];
      final next = points[(i + 1) % _sampleCount];
      final after = points[(i + 2) % _sampleCount];
      // Closed Catmull–Rom spline converted to cubic Béziers. Unlike a
      // polygon this maintains a continuous tangent at every sample.
      final firstControl = inside(current + (next - previous) / 6);
      final secondControl = inside(next - (after - current) / 6);
      path.cubicTo(
        firstControl.dx,
        firstControl.dy,
        secondControl.dx,
        secondControl.dy,
        next.dx,
        next.dy,
      );
    }
    return path..close();
  }
}

/// ShapeDecoration fills this border's outer path; the border has no stroke.
/// The same path is used by the glyph clipper in the dock row.
class _StationShapeBorder extends ShapeBorder {
  const _StationShapeBorder(this.contour);

  final _StationContour contour;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      contour.path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  bool operator ==(Object other) =>
      other is _StationShapeBorder &&
      listEquals(contour.radii, other.contour.radii);

  @override
  int get hashCode => Object.hashAll(contour.radii);
}
