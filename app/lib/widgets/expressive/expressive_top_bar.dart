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
    _largeTextHeight + actions.length * _wideActionHeight + _bottomHeight,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final route = ModalRoute.of(context);
      final implied =
          automaticallyImplyLeading && (route?.impliesAppBarDismissal ?? false)
          ? route is PageRoute<dynamic> && route.fullscreenDialog
                ? const CloseButton()
                : const BackButton()
          : null;
      final back = leading ?? implied;
      final backGap = (titleSpacing ?? _actionGap).clamp(_actionGap, 24.0);
      final contentWidth = (box.maxWidth - _gutter * 2).clamp(
        0.0,
        double.infinity,
      );
      final scaler = MediaQuery.textScalerOf(context);
      final titleHeight = scaler.scale(22) > 31
          ? _largeTextHeight
          : _singleRowHeight;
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
              widthForTitle < titleTarget);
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
          bottom: bottom,
          title: Padding(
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
      );
    },
  );

  Widget _titlePill(BuildContext context, double rowHeight) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.titleLarge ?? const TextStyle(fontSize: 22))
        .copyWith(color: theme.colorScheme.onSurface);
    // The slot reserves the action positions. Let short titles sit on their
    // own surface instead of filling that slot with a long empty lozenge.
    return Semantics(
      header: true,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: _pillRadius,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 48, maxHeight: rowHeight - 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
    final control = _semanticControl(action);
    if (control is ExpressiveIconButton) return action;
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
            color: scheme.surfaceContainerHigh,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: action,
          ),
        ),
      );
    }
    // Legacy tab-dependent actions can be builders rather than IconButtons.
    // Set their local icon style instead of imposing a circle on arbitrary
    // custom content (including wide text buttons and progress rows).
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHigh,
          foregroundColor: scheme.onSurface,
          minimumSize: const Size.square(48),
          shape: const CircleBorder(),
        ),
      ),
      child: action,
    );
  }
}

/// Keep a title in system-scaled type whenever it fits in one or two lines.
/// If a particularly long translation cannot fit, scale its full text down
/// instead of making it ambiguous with ellipses or clipping the toolbar.
class _AdaptivePillTitle extends StatelessWidget {
  const _AdaptivePillTitle({required this.text});

  final Text text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = DefaultTextStyle.of(context).style.merge(text.style);
      final scaler = text.textScaler ?? MediaQuery.textScalerOf(context);
      final direction = text.textDirection ?? Directionality.of(context);
      final locale = text.locale ?? Localizations.maybeLocaleOf(context);
      final painter = TextPainter(
        text: TextSpan(text: text.data, style: style),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
        maxLines: 2,
      );
      var width = box.maxWidth;
      if (width <= 0) {
        painter.dispose();
        return Text(text.data!);
      }
      if (width.isFinite) {
        painter.layout(maxWidth: width);
        final limit = width * 3;
        while (painter.didExceedMaxLines && width < limit) {
          width *= 1.2;
          painter.layout(maxWidth: width);
        }
      }
      painter.dispose();
      return FittedBox(
        alignment: AlignmentDirectional.centerStart,
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Text(
            text.data!,
            key: text.key,
            style: style,
            textScaler: scaler,
            textDirection: direction,
            locale: locale,
            semanticsLabel: text.semanticsLabel,
            textAlign: text.textAlign,
          ),
        ),
      );
    },
  );
}
