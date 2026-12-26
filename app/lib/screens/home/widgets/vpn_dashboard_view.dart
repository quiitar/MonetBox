import 'package:flutter/material.dart';

import '../../../models/home_state.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/app_brand.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'expressive_dashboard.dart';

/// Scroll when large fonts or landscape demand it; otherwise leave a quiet
/// gap between the connection hero and the single current-route card.
class VpnDashboardView extends StatelessWidget {
  const VpnDashboardView({
    super.key,
    required this.state,
    required this.onToggle,
    required this.headerAction,
    required this.route,
    this.checkingLabel,
    this.preparing = false,
    this.needsServer = false,
    this.traffic,
    this.notices,
  });

  final HomeState state;
  final VoidCallback? onToggle;
  final Widget headerAction;
  final Widget route;
  final String? checkingLabel;
  final bool preparing;
  final bool needsServer;
  final Widget? traffic;
  final Widget? notices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final checking = checkingLabel != null;
    final connecting =
        state.tunnel == TunnelStatus.connecting || checking || preparing;
    final stopping = state.tunnel == TunnelStatus.stopping;
    final label = checking
        ? getLocalText.s('Cancel')
        : state.tunnelUp
        ? getLocalText.s('Disconnect')
        : stopping
        ? getLocalText.s('Stopping…')
        : connecting
        ? getLocalText.s('Wait')
        : needsServer
        ? getLocalText.s('Add server')
        : getLocalText.s('Connect');
    final status =
        checkingLabel ??
        (preparing ? getLocalText.s('Connecting…') : state.tunnel.label());
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
    );
    final since = state.connectedSince;
    final trafficPane = traffic == null
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(top: 14), child: traffic!);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          ExpressiveTopBar(
            title: const Text(kAppName), // l10n-exempt: app brand
            automaticallyImplyLeading: false,
            actions: [headerAction],
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, limits) {
                // Anchor the switch to its own viewport position, independently
                // of traffic appearing/disappearing or the currently drawn route.
                // The single scroll view owns overflow on shorter displays.
                final compact =
                    limits.maxWidth < 360 ||
                    MediaQuery.textScalerOf(context).scale(16) > 22 ||
                    limits.maxHeight < 520;
                final heroTop = compact
                    ? (limits.maxHeight * .055).clamp(16.0, 28.0)
                    : (limits.maxHeight * .155).clamp(20.0, 100.0);
                return SingleChildScrollView(
                  key: const PageStorageKey('vpn-dashboard-scroll'),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: limits.maxHeight),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 520,
                          minHeight: limits.maxHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            16,
                            0,
                            16,
                            16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(
                                  top: heroTop,
                                  bottom: 28,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Center(
                                      child: ExpressiveVpnButton(
                                        label: label,
                                        icon: checking || stopping
                                            ? Icons.stop_circle_outlined
                                            : state.tunnelUp
                                            ? Icons.verified_user_outlined
                                            : needsServer
                                            ? Icons.add_rounded
                                            : Icons.power_settings_new_rounded,
                                        active: state.tunnelUp,
                                        transitioning: connecting || stopping,
                                        disconnecting: stopping,
                                        onPressed: onToggle,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Semantics(
                                      liveRegion: true,
                                      child: _StatusSwitch(
                                        duration: duration,
                                        child: WholeWordLabel(
                                          status,
                                          key: ValueKey(status),
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.headlineMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: cs.onSurface,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    _StatusSwitch(
                                      duration: duration,
                                      child: state.tunnelUp && since != null
                                          ? Text(
                                              key: const ValueKey('vpn-uptime'),
                                              _sessionClock(
                                                DateTime.now().difference(
                                                  since,
                                                ),
                                              ),
                                              textAlign: TextAlign.center,
                                              style:
                                                  metricStyle(
                                                    theme.textTheme.titleMedium,
                                                  )?.copyWith(
                                                    fontWeight: FontWeight.w500,
                                                    color: cs.onSurfaceVariant,
                                                  ),
                                            )
                                          : const SizedBox.shrink(
                                              key: ValueKey('vpn-no-uptime'),
                                            ),
                                    ),
                                    if (ExpressiveMotion.reduce(context))
                                      trafficPane
                                    else
                                      AnimatedSize(
                                        duration: ExpressiveMotion.quickSpatial,
                                        curve: ExpressiveMotion.spatialCurve,
                                        alignment: Alignment.topCenter,
                                        child: trafficPane,
                                      ),
                                  ],
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      start: 4,
                                      bottom: 8,
                                    ),
                                    child: Text(
                                      state.tunnelUp &&
                                              state.activeInGroup != null
                                          ? getLocalText.s('Current route')
                                          : getLocalText.s('Route'),
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  route,
                                  ?notices,
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Language-independent clock reading; large sessions retain their full hours.
String _sessionClock(Duration elapsed) {
  final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
  String digits(int value) => value.toString().padLeft(2, '0');
  return '${digits(seconds ~/ 3600)}:${digits(seconds ~/ 60 % 60)}:${digits(seconds % 60)}';
}

class _StatusSwitch extends StatelessWidget {
  const _StatusSwitch({required this.child, required this.duration});

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (duration == Duration.zero) return child;
    return AnimatedSwitcher(
      duration: duration,
      // Staged fade-through: exit occupies the first 40%, entry starts
      // after 30%. The short low-opacity overlap avoids a blank flash and
      // never superimposes two fully legible status labels.
      switchInCurve: const Interval(
        .30,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      switchOutCurve: const Interval(
        .60,
        1,
        curve: ExpressiveMotion.effectsCurve,
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        children: [
          for (final outgoing in previous)
            ExcludeSemantics(child: IgnorePointer(child: outgoing)),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .22),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
