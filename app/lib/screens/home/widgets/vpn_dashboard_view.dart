import 'package:flutter/material.dart';

import '../../../models/home_state.dart';
import '../../../services/format_utils.dart';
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
      ExpressiveMotion.effects,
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
              builder: (context, limits) => SingleChildScrollView(
                key: const PageStorageKey('vpn-dashboard-scroll'),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: limits.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          20,
                          16,
                          14,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 8),
                            Center(
                              child: ExpressiveVpnButton(
                                label: label,
                                icon: checking || stopping
                                    ? Icons.stop_circle_outlined
                                    : state.tunnelUp
                                    ? Icons.shield_rounded
                                    : needsServer
                                    ? Icons.add_rounded
                                    : Icons.power_settings_new_rounded,
                                active: state.tunnelUp,
                                transitioning: connecting || stopping,
                                disconnecting: stopping,
                                onPressed: onToggle,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Semantics(
                              liveRegion: true,
                              child: _StatusSwitch(
                                duration: duration,
                                child: Text(
                                  status,
                                  key: ValueKey(status),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: cs.onSurface,
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            _StatusSwitch(
                              duration: duration,
                              child: state.tunnelUp && since != null
                                  ? Text(
                                      key: const ValueKey('vpn-uptime'),
                                      formatDuration(
                                        DateTime.now().difference(since),
                                        daysRollup: true,
                                      ),
                                      textAlign: TextAlign.center,
                                      style: metricStyle(
                                        theme.textTheme.titleMedium,
                                      )?.copyWith(color: cs.onSurfaceVariant),
                                    )
                                  : const SizedBox.shrink(
                                      key: ValueKey('vpn-no-uptime'),
                                    ),
                            ),
                            if (ExpressiveMotion.reduce(context))
                              trafficPane
                            else
                              AnimatedSize(
                                duration: ExpressiveMotion.spatial,
                                curve: ExpressiveMotion.spatialCurve,
                                alignment: Alignment.topCenter,
                                child: trafficPane,
                              ),
                            const SizedBox(height: 38),
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 4,
                                bottom: 8,
                              ),
                              child: Text(
                                getLocalText.s('Current route'),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            route,
                            ?notices,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
      switchInCurve: ExpressiveMotion.effectsCurve,
      switchOutCurve: ExpressiveMotion.effectsCurve,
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
