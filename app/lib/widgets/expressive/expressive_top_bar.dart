part of 'expressive_widgets.dart';

/// The toolbar shared by tab roots and pushed screens. The structural AppBar
/// still provides status bar insets, bottom tabs and route semantics; none of
/// its stock buttons or flat title are used.
class ExpressiveTopBar extends StatelessWidget implements PreferredSizeWidget {
  const ExpressiveTopBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.automaticallyImplyLeading = true,
    this.bottom,
    this.titleSpacing,
  });

  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  final bool automaticallyImplyLeading;
  final PreferredSizeWidget? bottom;
  final double? titleSpacing;

  static const _singleRowHeight = 72.0;
  static const _largeTextHeight = 92.0;
  static const _maxTitleHeight = 320.0;
  static const _gutter = 16.0;
  static const _actionGap = 8.0;
  static const _normalActionHeight = 56.0;
  static const _wideActionHeight = 68.0;
  double get _bottomHeight => bottom?.preferredSize.height ?? 0;

  /// Returns a conservative width only for a known control. A custom builder
  /// can reveal or widen a group of controls without rebuilding the top bar;
  /// its width is unknown, so it must have the full available action row.
  double? _actionWidth(BuildContext context, Widget action) {
    switch (action) {
      case ExpressiveIconButton() || IconButton():
        return 48;
      case PopupMenuButton<Object?>(child: null):
        return 48;
      case MergeSemantics(child: final Widget child) ||
          Semantics(child: final Widget child) ||
          Tooltip(child: final Widget child):
        return _actionWidth(context, child);
      case Padding(child: final Widget child, :final padding):
        final width = _actionWidth(context, child);
        return width == null
            ? null
            : width + padding.resolve(Directionality.of(context)).horizontal;
      case SizedBox(width: final double width):
        return width;
      case Icon(:final size):
        return size ?? 24;
      case ButtonStyleButton(
            child: Text(:final data, :final style, :final textScaler),
          )
          when data != null:
        final painter = TextPainter(
          text: TextSpan(
            text: data,
            style: Theme.of(context).textTheme.labelLarge?.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: textScaler ?? MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        // Include generous button content padding and state-layer tap padding.
        final width = (painter.width + 64).clamp(64.0, double.infinity);
        painter.dispose();
        return width;
      default:
        return null;
    }
  }

  int _actionRows(List<double> widths, double available) {
    var rows = 1;
    var used = 0.0;
    for (final estimate in widths) {
      final width = estimate.clamp(0.0, available);
      if (used > 0 && used + _actionGap + width > available) {
        rows++;
        used = width;
      } else {
        used += (used > 0 ? _actionGap : 0) + width;
      }
    }
    return rows;
  }

  // This is the maximum Scaffold may give the bar. Its actual height is
  // selected below from width and text scale; main destinations stay compact.
  @override
  Size get preferredSize => Size.fromHeight(
    // Reserve room for a long translated heading before layout chooses the
    // actual height. The constraint below keeps ordinary headers compact.
    _maxTitleHeight + actions.length * _wideActionHeight + _bottomHeight,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final route = ModalRoute.of(context);
      final scoped = ThemeFeedbackScope.maybeOf(context) != null;
      void dismiss() {
        ThemeFeedbackScope.recordAccepted(
          context,
          ThemeFeedbackAction.commonBack,
          stock: ThemeFeedbackStockCues.materialTap,
          legacyMaterialTap: true,
        );
        Navigator.maybePop(context);
      }

      final implied =
          automaticallyImplyLeading && (route?.impliesAppBarDismissal ?? false)
          ? route is PageRoute<dynamic> && route.fullscreenDialog
                ? CloseButton(
                    style: scoped
                        ? const ButtonStyle(enableFeedback: false)
                        : null,
                    onPressed: scoped ? dismiss : null,
                  )
                : BackButton(
                    style: scoped
                        ? const ButtonStyle(enableFeedback: false)
                        : null,
                    onPressed: scoped ? dismiss : null,
                  )
          : null;
      final back = leading ?? implied;
      final backGap = (titleSpacing ?? _actionGap).clamp(_actionGap, 24.0);
      final contentWidth = (box.maxWidth - _gutter * 2).clamp(
        0.0,
        double.infinity,
      );
      final scaler = MediaQuery.textScalerOf(context);
      final estimates = [
        for (final action in actions) _actionWidth(context, action),
      ];
      final hasUnknown = estimates.any((width) => width == null);
      final actionWidths = [
        for (final width in estimates) width ?? contentWidth,
      ];
      final actionsWidth =
          actionWidths.fold<double>(0, (a, b) => a + b) +
          _actionGap * (actions.isEmpty ? 0 : actions.length - 1);
      final widthForTitle =
          contentWidth -
          (back == null ? 0 : 48 + backGap) -
          (actions.isEmpty ? 0 : 8) -
          actionsWidth;
      final titleTarget = 90 + scaler.scale(40);
      final stack =
          actions.isNotEmpty &&
          (hasUnknown ||
              actionsWidth > contentWidth * .5 ||
              widthForTitle < titleTarget ||
              widthForTitle < _titleWordWidth(context));
      final headingWidth = stack
          ? contentWidth - (back == null ? 0 : 48 + backGap)
          : widthForTitle;
      final titleHeight = _titleHeight(context, headingWidth);
      final rowHeight = hasUnknown || actionWidths.any((width) => width > 64)
          ? _wideActionHeight
          : _normalActionHeight;
      final height = stack
          ? titleHeight + rowHeight * _actionRows(actionWidths, contentWidth)
          : titleHeight;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: height + _bottomHeight + MediaQuery.paddingOf(context).top,
        ),
        child: AppBar(
          automaticallyImplyLeading: false,
          excludeHeaderSemantics: true,
          centerTitle: false,
          toolbarHeight: height,
          titleSpacing: 0,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: switch (ClientDesign.of(context)) {
            HomeDesign.editorial || HomeDesign.instrument => Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            _ => null,
          },
          bottom: bottom,
          // Flutter's stock AppBar clamps title text scaling to 1.34. Our
          // measured, reflowable toolbar has room for the actual system scale.
          title: Builder(
            builder: (barContext) => MediaQuery(
              data: MediaQuery.of(barContext).copyWith(textScaler: scaler),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _gutter),
                child: LayoutBuilder(
                  builder: (context, inner) {
                    final content = Row(
                      children: [
                        if (back != null) ...[
                          _tonalAction(context, back),
                          SizedBox(width: backGap),
                        ],
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: _titlePill(context, titleHeight),
                          ),
                        ),
                        if (actions.isNotEmpty && !stack) ...[
                          const SizedBox(width: _actionGap),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: actionsWidth),
                            child: _actionStrip(context),
                          ),
                        ],
                      ],
                    );
                    if (!stack) return SizedBox(height: height, child: content);
                    return SizedBox(
                      height: height,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: titleHeight - 8, child: content),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: _actionStrip(context),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  /// A title's longest naturally unbreakable word must fit inside the
  /// pill's padding at the requested text scale. If it cannot, reserve the
  /// entire row for the heading and put actions underneath.
  double _titleInset(BuildContext context) {
    final component = ExpressiveThemeExtension.of(
      context,
    ).component(ThemeComponentId.titlePill);
    if (component != null) return component.paddingDp?.toDouble() ?? 16;
    return switch (ClientDesign.of(context)) {
      HomeDesign.compact || HomeDesign.prism => 12,
      HomeDesign.mosaic => 0,
      HomeDesign.editorial || HomeDesign.instrument || HomeDesign.obsidian => 0,
      _ => 4,
    };
  }

  TextStyle _titleStyle(BuildContext context) {
    final theme = Theme.of(context);
    final typography = theme.textTheme;
    final base = typography.titleLarge ?? const TextStyle(fontSize: 22);
    return switch (ClientDesign.of(context)) {
      HomeDesign.editorial => (typography.headlineSmall ?? base).copyWith(
        fontWeight: FontWeight.w700,
      ),
      HomeDesign.compact => base.copyWith(fontWeight: FontWeight.w600),
      HomeDesign.instrument => (typography.titleLarge ?? base).copyWith(
        fontWeight: FontWeight.w700,
      ),
      HomeDesign.mosaic => (typography.headlineSmall ?? base).copyWith(
        fontWeight: FontWeight.w700,
      ),
      HomeDesign.prism => base.copyWith(fontWeight: FontWeight.w600),
      HomeDesign.obsidian => base.copyWith(fontWeight: FontWeight.w500),
      _ => base,
    };
  }

  double _titleVerticalInset(BuildContext context) =>
      ExpressiveThemeExtension.of(
        context,
      ).component(ThemeComponentId.titlePill)?.gapDp?.toDouble() ??
      6;

  double _titleWordWidth(BuildContext context) {
    final text = title;
    if (text is! Text || text.data == null) return 0;
    final style = _titleStyle(context).merge(text.style);
    final painter = TextPainter(
      text: TextSpan(text: text.data, style: style),
      textDirection: text.textDirection ?? Directionality.of(context),
      textScaler: text.textScaler ?? MediaQuery.textScalerOf(context),
      locale: text.locale ?? Localizations.maybeLocaleOf(context),
    )..layout();
    final width =
        painter.minIntrinsicWidth.ceilToDouble() + _titleInset(context) * 2 + 2;
    painter.dispose();
    return width;
  }

  double _titleHeight(BuildContext context, double availableWidth) {
    final scale = MediaQuery.textScalerOf(context);
    final minimum = switch (ClientDesign.of(context)) {
      HomeDesign.compact || HomeDesign.instrument => 64.0,
      HomeDesign.editorial || HomeDesign.mosaic => 80.0,
      HomeDesign.obsidian => 68.0,
      _ => _singleRowHeight,
    };
    final text = title;
    if (text is! Text || text.data == null) {
      return scale.scale(22) > 31 ? _largeTextHeight : minimum;
    }
    final style = _titleStyle(context).merge(text.style);
    final painter =
        TextPainter(
          text: TextSpan(text: text.data, style: style),
          textDirection: text.textDirection ?? Directionality.of(context),
          textScaler: text.textScaler ?? scale,
          locale: text.locale ?? Localizations.maybeLocaleOf(context),
          maxLines: text.maxLines,
        )..layout(
          maxWidth: (availableWidth - _titleInset(context) * 2).clamp(
            1.0,
            double.infinity,
          ),
        );
    // 12dp label padding, 8dp gap around the pill. Prefer more height over
    // altering the requested text size. Unusually long editable names still
    // have their full semantic title even if visually clipped by the viewport.
    final height =
        (painter.height.ceil() + _titleVerticalInset(context) * 2 + 8)
            .clamp(minimum, _maxTitleHeight)
            .toDouble();
    painter.dispose();
    return height;
  }

  Widget _titlePill(BuildContext context, double rowHeight) {
    final theme = Theme.of(context);
    final personalized =
        ExpressiveThemeExtension.of(
          context,
        ).component(ThemeComponentId.titlePill) !=
        null;
    final design = ClientDesign.of(context);
    final colors = theme.colorScheme;
    final style = _titleStyle(context).copyWith(color: colors.onSurface);
    final surface = personalized
        ? colors.surfaceContainerHigh
        : switch (design) {
            HomeDesign.compact => colors.surfaceContainerLow,
            HomeDesign.prism => colors.surfaceContainerHigh,
            _ => Colors.transparent,
          };
    // The title slot still reserves the real action positions. Tall text
    // uses block corners; it must never be clipped by a pill radius.
    final legacyRadius = rowHeight > _singleRowHeight
        ? ExpressiveThemeExtension.of(context).radius(
            BorderRadius.circular(28),
            component: ThemeComponentId.titlePill,
          )
        : _pillRadius;
    final radius = personalized || design.isLegacy
        ? legacyRadius
        : switch (design) {
            HomeDesign.compact => BorderRadius.circular(14),
            HomeDesign.mosaic => BorderRadius.zero,
            HomeDesign.prism => const BorderRadiusDirectional.only(
              topStart: Radius.circular(24),
              topEnd: Radius.circular(8),
              bottomStart: Radius.circular(8),
              bottomEnd: Radius.circular(24),
            ),
            _ => BorderRadius.zero,
          };
    return Semantics(
      header: true,
      child: Material(
        animationDuration: Duration.zero,
        color: surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 48, maxHeight: rowHeight - 8),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _titleInset(context),
              vertical: _titleVerticalInset(context),
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              heightFactor: 1,
              child: DefaultTextStyle(
                style: style,
                child: title is Text && (title as Text).data != null
                    ? _AdaptivePillTitle(text: title as Text)
                    : title,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionStrip(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: _actionGap,
    runSpacing: _actionGap,
    children: [for (final action in actions) _tonalAction(context, action)],
  );

  Widget _semanticControl(Widget action) => switch (action) {
    MergeSemantics(child: final Widget child) ||
    Semantics(child: final Widget child) ||
    Tooltip(child: final Widget child) => _semanticControl(child),
    _ => action,
  };

  Widget _tonalAction(BuildContext context, Widget action) {
    final scheme = Theme.of(context).colorScheme;
    final design = ClientDesign.of(context);
    final shape = switch (design) {
      HomeDesign.editorial => CircleBorder(
        side: BorderSide(color: scheme.outlineVariant),
      ),
      HomeDesign.compact => const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      HomeDesign.instrument => RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      HomeDesign.mosaic => const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.only(
          topStart: Radius.circular(18),
          topEnd: Radius.circular(10),
          bottomStart: Radius.circular(10),
          bottomEnd: Radius.circular(18),
        ),
      ),
      HomeDesign.prism => const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.only(
          topStart: Radius.circular(20),
          topEnd: Radius.circular(6),
          bottomStart: Radius.circular(6),
          bottomEnd: Radius.circular(20),
        ),
      ),
      _ => const CircleBorder(),
    };
    final surface = switch (design) {
      HomeDesign.editorial || HomeDesign.obsidian => Colors.transparent,
      HomeDesign.instrument || HomeDesign.compact => scheme.surfaceContainerLow,
      _ => scheme.surfaceContainerHigh,
    };
    final control = _semanticControl(action);
    if (control is ExpressiveIconButton) {
      return design.isLegacy
          ? action
          : _ClientTopBarActionScope(
              shape: shape,
              surface: surface,
              child: action,
            );
    }
    final popup = control is PopupMenuButton<Object?> && control.child == null;
    if (control is IconButton || popup) {
      return _PressFeedback(
        enabled: switch (control) {
          IconButton(:final onPressed) => onPressed != null,
          PopupMenuButton<Object?>(:final enabled) => enabled,
          _ => true,
        },
        child: SizedBox.square(
          dimension: 48,
          child: Material(
            animationDuration: Duration.zero,
            color: surface,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: action,
          ),
        ),
      );
    }
    // Unknown builders may expose a wide custom control; keep their layout.
    final themed = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: surface,
          foregroundColor: scheme.onSurface,
          minimumSize: const Size.square(48),
          shape: shape,
        ),
      ),
      child: action,
    );
    return design.isLegacy
        ? themed
        : _ClientTopBarActionScope(
            shape: shape,
            surface: surface,
            child: themed,
          );
  }
}

// Keep toolbar-specific surfaces local; the surrounding design still
// determines the common action vocabulary and hit surfaces.
class _ClientTopBarActionScope extends InheritedWidget {
  const _ClientTopBarActionScope({
    required this.shape,
    required this.surface,
    required super.child,
  });
  final ShapeBorder shape;
  final Color surface;
  static _ClientTopBarActionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ClientTopBarActionScope>();
  @override
  bool updateShouldNotify(_ClientTopBarActionScope oldWidget) =>
      shape != oldWidget.shape || surface != oldWidget.surface;
}

/// Allow a long title to wrap at the system text scale. The parent measured
/// the same scaled paragraph; never transform the text down to fit a lozenge.
class _AdaptivePillTitle extends StatelessWidget {
  const _AdaptivePillTitle({required this.text});

  final Text text;

  @override
  Widget build(BuildContext context) => Text(
    text.data!,
    key: text.key,
    style: text.style,
    textScaler: text.textScaler,
    textDirection: text.textDirection,
    locale: text.locale,
    semanticsLabel: text.semanticsLabel,
    textAlign: text.textAlign,
    maxLines: text.maxLines,
    overflow: text.overflow,
    softWrap: text.softWrap,
  );
}
