import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/spring_motion.dart';

class ActiveRouteCard extends StatelessWidget {
  const ActiveRouteCard({
    super.key,
    required this.nodeName,
    this.subscriptionName,
    this.latency,
    this.automatic = false,
    this.onSelect,
    this.onPing,
  });

  final String nodeName;
  final String? subscriptionName;
  final int? latency;
  final bool automatic;
  final VoidCallback? onSelect;
  final VoidCallback? onPing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: const ValueKey('active-route-card'),
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              CircleAvatar(
                foregroundColor: colors.onTertiaryContainer,
                backgroundColor: colors.tertiaryContainer,
                child: Icon(
                  automatic ? Icons.bolt_rounded : Icons.route_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nodeName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (subscriptionName?.isNotEmpty == true)
                          Text(
                            subscriptionName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (automatic) Text(getLocalText.s('Auto-select')),
                        if (latency != null && latency! > 0)
                          Text(
                            getLocalText.s('%d ms', latency!),
                            style: metricStyle(
                              theme.textTheme.labelLarge,
                            )?.copyWith(color: colors.primary),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onPing != null)
                IconButton(
                  tooltip: getLocalText.s('Test latency'),
                  onPressed: onPing,
                  icon: const Icon(Icons.speed),
                ),
              if (onSelect != null) const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class ExpressiveVpnButton extends StatefulWidget {
  const ExpressiveVpnButton({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    required this.transitioning,
    required this.onPressed,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final bool active;
  final bool transitioning;
  final VoidCallback? onPressed;
  final bool compact;

  @override
  State<ExpressiveVpnButton> createState() => _ExpressiveVpnButtonState();
}

class _ExpressiveVpnButtonState extends State<ExpressiveVpnButton>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController.unbounded(
    vsync: this,
    value: _position,
  );
  double get _position => widget.transitioning
      ? 1
      : widget.active
      ? 2
      : 0;

  @override
  void didUpdateWidget(ExpressiveVpnButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transitioning != oldWidget.transitioning ||
        widget.active != oldWidget.active) {
      moveWithExpressiveSpring(
        _animation,
        _position,
        reduceMotion: MediaQuery.disableAnimationsOf(context),
      );
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final value = _animation.value.clamp(0.0, 2.0);
        final radius = BorderRadius.lerp(
          value <= 1
              ? BorderRadius.circular(48)
              : const BorderRadius.horizontal(
                  left: Radius.circular(24),
                  right: Radius.circular(44),
                ),
          value <= 1
              ? const BorderRadius.horizontal(
                  left: Radius.circular(24),
                  right: Radius.circular(44),
                )
              : BorderRadius.circular(28),
          value <= 1 ? value : value - 1,
        )!;
        final background = value <= 1
            ? Color.lerp(colors.primary, colors.primaryContainer, value)
            : Color.lerp(
                colors.primaryContainer,
                colors.tertiaryContainer,
                value - 1,
              );
        final foreground = value <= 1
            ? Color.lerp(colors.onPrimary, colors.onPrimaryContainer, value)
            : Color.lerp(
                colors.onPrimaryContainer,
                colors.onTertiaryContainer,
                value - 1,
              );
        return FilledButton(
          key: const ValueKey('expressive-vpn-button'),
          autofocus: true,
          onPressed: widget.onPressed,
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: radius),
            backgroundColor: background,
            foregroundColor: foreground,
            disabledBackgroundColor: widget.transitioning
                ? colors.primaryContainer
                : null,
            disabledForegroundColor: widget.transitioning
                ? colors.onPrimaryContainer
                : null,
            padding: widget.compact
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7)
                : const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            minimumSize: Size(
              0,
              widget.compact ? 44 : lerpDouble(64, 72, value / 2)!,
            ),
          ),
          child: Row(
            mainAxisSize: widget.compact ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: widget.compact ? 20 : 26),
              SizedBox(width: widget.compact ? 6 : 12),
              Flexible(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  maxLines: widget.compact ? 2 : null,
                  overflow: widget.compact ? TextOverflow.ellipsis : null,
                  style:
                      (widget.compact
                              ? Theme.of(context).textTheme.labelLarge
                              : Theme.of(context).textTheme.titleLarge)
                          ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
