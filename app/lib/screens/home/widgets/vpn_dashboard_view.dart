import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/home_state.dart';
import '../../../models/home_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/app_brand.dart';
import '../../../ui/theme/client_design.dart';
import '../../../models/theme_personalization.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'client_home_composition.dart';
import 'expressive_dashboard.dart';

/// This surface's actual existing owner: raw medium impact on pointer-down
/// and no framework click. The user can customize each accepted action
/// independently without changing other owners of the same wire action.
const vpnHeroStockFeedback = ThemeFeedbackCue(
  sound: ThemeFeedbackSound.off(),
  haptic: ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset.mediumImpact),
);

/// Shared by the rendered hero and the live acceptance guard in HomeScreen.
/// Checking is the only cancellable pending state. Pending native connect or
/// stop has no action, even when a stale callback was previously enabled.
ThemeFeedbackAction? dashboardHeroAction({
  required HomeState state,
  required bool checking,
  required bool preparing,
  required bool needsServer,
  required bool enabled,
}) {
  if (!enabled ||
      state.tunnel == TunnelStatus.connecting ||
      state.tunnel == TunnelStatus.stopping ||
      state.tunnel == TunnelStatus.unknown) {
    return null;
  }
  if (checking && !state.tunnelUp) return ThemeFeedbackAction.homeCancel;
  if (preparing || state.busy) {
    return null;
  }
  if (state.tunnelUp) return ThemeFeedbackAction.homeDisconnect;
  return needsServer
      ? ThemeFeedbackAction.sourceAdd
      : ThemeFeedbackAction.homeConnect;
}

/// A stop warning approves only the tunnel that was live when it opened.
/// Connected again after an unrelated native transition is not that tunnel.
bool dashboardHeroStopCanConfirm({
  required HomeState state,
  required int openedEpoch,
  required int currentEpoch,
  required bool visible,
}) => visible && openedEpoch == currentEpoch && state.tunnelUp && !state.busy;

typedef VpnHeroActionCallback =
    void Function(ThemeFeedbackAction action, bool legacyPressAttempted);

/// The route is the first secondary action, ahead of session telemetry.
/// On a short display the single scroll view owns overflow; the hero stays
/// anchored and the normal-length route remains reachable above the dock.
class VpnDashboardView extends StatelessWidget {
  const VpnDashboardView({
    super.key,
    required this.state,
    required this.onToggle,
    required this.headerAction,
    required this.route,
    this.checkingLabel,
    this.signal = false,
    this.preparing = false,
    this.needsServer = false,
    this.traffic,
    this.notices,
    this.secondaryNotices,
    this.onHeroAction,
    this.onOpenDiagnostics,
  });

  final HomeState state;
  final bool signal;
  final VoidCallback? onToggle;
  final VpnHeroActionCallback? onHeroAction;
  final VoidCallback? onOpenDiagnostics;
  final Widget headerAction;
  final Widget route;
  final String? checkingLabel;
  final bool preparing;
  final bool needsServer;
  final Widget? traffic;
  final Widget? notices;
  final Widget? secondaryNotices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final checking =
        checkingLabel != null &&
        !state.tunnelUp &&
        state.tunnel != TunnelStatus.connecting &&
        state.tunnel != TunnelStatus.stopping;
    final connecting =
        state.tunnel == TunnelStatus.connecting || checking || preparing;
    final stopping = state.tunnel == TunnelStatus.stopping;
    final heroAction = dashboardHeroAction(
      state: state,
      checking: checking,
      preparing: preparing,
      needsServer: needsServer,
      enabled: onToggle != null,
    );
    // Without a configured server, the route card would be a second inert
    // surface explaining the same setup action. Keep pending/error states
    // in the regular dashboard; they still have their real diagnostics.
    final setup =
        needsServer &&
        !connecting &&
        !state.busy &&
        state.lastError == null &&
        !state.configLoadError &&
        state.tunnel == TunnelStatus.disconnected;
    // The label follows the one accepted action, not an unrelated native
    // flag. A disabled or unknown state must not advertise a Connect tap.
    final label = switch (heroAction) {
      ThemeFeedbackAction.homeCancel => getLocalText.s('Cancel'),
      ThemeFeedbackAction.homeDisconnect => getLocalText.s('Disconnect'),
      ThemeFeedbackAction.sourceAdd => getLocalText.s('Add server'),
      ThemeFeedbackAction.homeConnect => getLocalText.s('Connect'),
      _ => stopping ? getLocalText.s('Stopping…') : getLocalText.s('Wait'),
    };
    final status =
        (checking ? checkingLabel : null) ??
        (preparing ? getLocalText.s('Connecting…') : state.tunnel.label());
    final showRecovery =
        onOpenDiagnostics != null &&
        !state.tunnelUp &&
        !connecting &&
        !stopping &&
        (state.lastError != null ||
            state.configLoadError ||
            state.tunnel == TunnelStatus.unknown ||
            state.tunnel == TunnelStatus.error ||
            state.tunnel == TunnelStatus.revoked);
    final statusInk = switch (state.tunnel) {
      TunnelStatus.connected => cs.primary,
      TunnelStatus.error || TunnelStatus.revoked => cs.error,
      TunnelStatus.connecting || TunnelStatus.stopping => cs.secondary,
      _ => cs.onSurface,
    };
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    final compactHeader = largeText && MediaQuery.sizeOf(context).width < 380;
    final confirmedRoute =
        state.tunnelUp && state.activeInGroup != null && !stopping;
    final routeLabel = confirmedRoute
        ? getLocalText.s('Current route')
        : getLocalText.s('Route');
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.quickSpatial,
      group: ThemeMotionGroup.hero,
    );
    final since = state.connectedSince;
    Widget clockLabel({bool? alignStart, TextStyle? textStyle, Color? ink}) =>
        state.tunnelUp && since != null
        ? Text(
            key: const ValueKey('vpn-uptime'),
            _sessionClock(DateTime.now().difference(since)),
            textAlign: (alignStart ?? signal)
                ? TextAlign.start
                : TextAlign.center,
            style:
                metricStyle(
                  textStyle ??
                      (signal
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.titleMedium),
                )?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: ink ?? cs.onSurfaceVariant,
                ),
          )
        : const SizedBox.shrink(key: ValueKey('vpn-no-uptime'));
    final uptime = clockLabel();
    final design = ClientDesign.of(context);
    final designed = !signal && !design.isLegacy;

    final content = SafeArea(
      bottom: false,
      child: Column(
        children: [
          if (designed)
            _DesignedBrandBar(action: headerAction, design: design)
          else if (compactHeader)
            _CompactBrandBar(action: headerAction)
          else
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
                final heroTop = signal
                    ? (compact
                          ? 12.0
                          : (limits.maxHeight * .074).clamp(34.0, 54.0))
                    : setup
                    ? (compact
                          ? 12.0
                          : (limits.maxHeight * .09).clamp(28.0, 48.0))
                    : compact
                    ? 0.0
                    : (limits.maxHeight * .055).clamp(16.0, 40.0);
                // Keep the connection instrument on the page itself. There is
                // no frame, artificial route graphic or enclosing surface.
                Widget field(Widget child) => signal || setup || compact
                    ? child
                    : Padding(
                        key: const ValueKey('vpn-route-composition'),
                        padding: const EdgeInsets.only(top: 18, bottom: 10),
                        child: child,
                      );
                final heroDiameter = setup
                    ? (compact ? 124.0 : 152.0)
                    : compact
                    ? 148.0
                    : (limits.maxWidth * .51).clamp(180.0, 208.0);
                final statusStyle = signal
                    ? (largeText
                          ? theme.textTheme.headlineSmall
                          : compact || setup
                          ? theme.textTheme.headlineMedium
                          : theme.textTheme.displayMedium)
                    : largeText || setup
                    ? theme.textTheme.titleMedium
                    : compact
                    ? theme.textTheme.headlineSmall
                    : theme.textTheme.headlineLarge;

                // Do not spend the first fold on secondary session readings.
                // At large text sizes the clock moves together with telemetry
                // below the route; neither scales down the requested text.
                final telemetry = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!signal && compact && state.tunnelUp && since != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: uptime,
                      ),
                    if (traffic != null)
                      Padding(
                        padding: EdgeInsets.only(top: signal ? 22 : 8),
                        child: traffic!,
                      ),
                  ],
                );
                Widget heroButton([double? diameter]) => ExpressiveVpnButton(
                  size: diameter ?? heroDiameter,
                  signal: signal,
                  label: label,
                  aliasId:
                      heroAction == null ||
                          checking ||
                          connecting ||
                          stopping ||
                          needsServer
                      ? null
                      : state.tunnelUp
                      ? ThemeLabelId.homeDisconnectAlias
                      : ThemeLabelId.homeConnectAlias,
                  icon: checking || stopping
                      ? Icons.stop_circle_outlined
                      : state.tunnelUp
                      ? Icons.verified_user_outlined
                      : needsServer && !connecting
                      ? Icons.add_rounded
                      : Icons.power_settings_new_rounded,
                  active: state.tunnelUp,
                  transitioning: connecting || stopping,
                  disconnecting: stopping,
                  onPressed: heroAction == null ? null : onToggle,
                  actionIdentity: heroAction,
                  ownsAcceptedFeedback:
                      heroAction == null || onHeroAction == null
                      ? null
                      : () => ThemeFeedbackScope.ownsCurrent(
                          context,
                          heroAction,
                          stock: vpnHeroStockFeedback,
                        ),
                  onAcceptedTap: heroAction == null || onHeroAction == null
                      ? null
                      : (legacyPressAttempted) =>
                            onHeroAction!(heroAction, legacyPressAttempted),
                );
                Widget statusLabel({
                  bool? alignStart,
                  TextStyle? textStyle,
                  Color? ink,
                }) => Semantics(
                  liveRegion: true,
                  child: _StatusSwitch(
                    duration: duration,
                    alignment: (alignStart ?? signal)
                        ? AlignmentDirectional.centerStart
                        : Alignment.center,
                    child: WholeWordLabel(
                      status,
                      key: ValueKey(status),
                      textAlign: (alignStart ?? signal)
                          ? TextAlign.start
                          : TextAlign.center,
                      style: (textStyle ?? statusStyle)?.copyWith(
                        fontWeight: ExpressiveThemeExtension.of(
                          context,
                        ).weight(FontWeight.w600),
                        color:
                            ink ??
                            ((signal || alignStart != null) &&
                                    state.tunnel != TunnelStatus.error &&
                                    state.tunnel != TunnelStatus.revoked
                                ? cs.onSurface
                                : statusInk),
                      ),
                    ),
                  ),
                );
                Widget setupHeading() => Semantics(
                  header: true,
                  child: Text(
                    getLocalText.s('VPN is not set up yet'),
                    key: const ValueKey('vpn-setup-heading'),
                    textAlign: TextAlign.center,
                    style: (compact
                        ? theme.textTheme.titleLarge
                        : theme.textTheme.headlineMedium),
                  ),
                );
                Widget setupGuide() => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      getLocalText.s(
                        'Connect a subscription or add a node manually to get started.',
                      ),
                      key: const ValueKey('vpn-setup-guide'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
                Widget recoveryControl() => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    button: true,
                    child: ExpressivePressable(
                      key: const ValueKey('home-recovery-diagnostics'),
                      color: cs.surfaceContainerHigh,
                      feedbackAction: ThemeFeedbackAction.settingsDiagnostics,
                      onTap: onOpenDiagnostics,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Icon(
                              Icons.troubleshoot_outlined,
                              color: cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(getLocalText.s('Diagnostics')),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
                Widget routeHeading() => Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 4,
                    bottom: 8,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      routeLabel,
                      key: ValueKey(
                        confirmedRoute
                            ? 'route-state-confirmed'
                            : 'route-state-open',
                      ),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: confirmedRoute
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
                if (designed) {
                  final start = ClientHomeComposition.startAligned(design);
                  final forma =
                      design == HomeDesign.mosaic ||
                      design == HomeDesign.obsidian;
                  final instrument =
                      design == HomeDesign.instrument ||
                      design == HomeDesign.prism;
                  final error =
                      state.tunnel == TunnelStatus.error ||
                      state.tunnel == TunnelStatus.revoked;
                  final panel = forma
                      ? (error ? cs.errorContainer : cs.secondaryContainer)
                      : null;
                  final ink = forma
                      ? (error ? cs.onErrorContainer : cs.onSecondaryContainer)
                      : null;

                  // Keep the high-contrast display hierarchy, without breaking
                  // long localized status words at narrow or large text sizes.
                  final available =
                      (limits.maxWidth.clamp(0, 520) -
                              (forma
                                  ? 72
                                  : instrument
                                  ? 64
                                  : 32))
                          .clamp(0.0, 520.0)
                          .toDouble();
                  final ideal = ClientHomeComposition.statusStyle(
                    theme,
                    design,
                    largeText: largeText,
                  );
                  final candidates =
                      [
                        ideal,
                        if (!largeText) theme.textTheme.headlineSmall,
                        theme.textTheme.titleLarge,
                        theme.textTheme.titleMedium,
                      ].map(
                        (type) => type?.copyWith(
                          fontWeight: ExpressiveThemeExtension.of(
                            context,
                          ).weight(FontWeight.w600),
                        ),
                      );
                  final statusType = candidates.firstWhere(
                    (type) =>
                        [
                          status,
                          for (final tunnel in TunnelStatus.values)
                            tunnel.label(),
                        ].every(
                          (value) =>
                              WholeWordLabel.longestWordWidth(
                                context,
                                value,
                                type,
                              ) <=
                              available,
                        ),
                    orElse: () => theme.textTheme.titleMedium,
                  );
                  return ClientHomeComposition(
                    design: design,
                    viewport: limits,
                    status: statusLabel(
                      alignStart: start,
                      textStyle: statusType,
                      ink: ink,
                    ),
                    heroBuilder: heroButton,
                    statusPanelColor: panel,
                    uptime: state.tunnelUp && since != null
                        ? clockLabel(
                            alignStart: start,
                            textStyle: ClientHomeComposition.clockStyle(
                              theme,
                              design,
                              largeText: largeText,
                            ),
                            ink: ink,
                          )
                        : null,
                    setupHeading: setup ? setupHeading() : null,
                    setupGuide: setup ? setupGuide() : null,
                    notices: notices,
                    recovery: showRecovery ? recoveryControl() : null,
                    routeHeader: setup ? null : routeHeading(),
                    route: setup ? null : route,
                    telemetry: setup ? null : traffic,
                    secondaryNotices: secondaryNotices,
                  );
                }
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
                          padding: EdgeInsetsDirectional.fromSTEB(
                            16,
                            0,
                            16,
                            compact ? 8 : 16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(
                                  top: heroTop,
                                  bottom: signal
                                      ? 18
                                      : compact
                                      ? 4
                                      : 18,
                                ),
                                child: field(
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (setup) ...[
                                        setupHeading(),
                                        SizedBox(height: compact ? 12 : 24),
                                      ],
                                      if (signal) ...[
                                        statusLabel(),
                                        if (state.tunnelUp &&
                                            since != null) ...[
                                          const SizedBox(height: 4),
                                          _StatusSwitch(
                                            duration: duration,
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: uptime,
                                          ),
                                        ],
                                        SizedBox(height: compact ? 14 : 26),
                                        heroButton(),
                                      ] else ...[
                                        Center(child: heroButton()),
                                        SizedBox(height: compact ? 6 : 12),
                                        statusLabel(),
                                        if (!compact) ...[
                                          const SizedBox(height: 4),
                                          _StatusSwitch(
                                            duration: duration,
                                            child: uptime,
                                          ),
                                        ],
                                      ],
                                      if (setup) ...[
                                        const SizedBox(height: 12),
                                        setupGuide(),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Errors that prevent a connection take
                                  // priority over route selection. Other
                                  // notices do not push the normal route down.
                                  ?notices,
                                  if (showRecovery) recoveryControl(),
                                  if (!setup) ...[
                                    if (!compact || signal) routeHeading(),
                                    if (compact && !signal)
                                      Semantics(label: routeLabel, child: route)
                                    else
                                      route,
                                    if (ExpressiveMotion.reduce(
                                      context,
                                      group: ThemeMotionGroup.expand,
                                    ))
                                      telemetry
                                    else
                                      AnimatedSize(
                                        duration: ExpressiveMotion.duration(
                                          context,
                                          ExpressiveMotion.quickSpatial,
                                          group: ThemeMotionGroup.expand,
                                        ),
                                        curve: ExpressiveMotion.spatialCurveFor(
                                          context,
                                          ThemeMotionGroup.expand,
                                        ),
                                        alignment: Alignment.topCenter,
                                        child: telemetry,
                                      ),
                                  ],
                                  ?secondaryNotices,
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
    // RenderView samples the system status inset, not the toolbar hidden
    // below SafeArea. Keep the platform icon policy attached to the actual
    // surface even when large text swaps AppBar for the compact brand row.
    final surfaceBrightness = ThemeData.estimateBrightnessForColor(cs.surface);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: surfaceBrightness,
        statusBarIconBrightness: surfaceBrightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: content,
    );
  }
}

class _DesignedBrandBar extends StatelessWidget {
  const _DesignedBrandBar({required this.action, required this.design});

  final Widget action;
  final HomeDesign design;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final atlas =
        design == HomeDesign.editorial || design == HomeDesign.compact;
    final compact = MediaQuery.textScalerOf(context).scale(16) > 22;
    final heading = atlas
        ? theme.textTheme.headlineLarge
        : theme.textTheme.headlineMedium;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    kAppName, // l10n-exempt: app brand
                    style: (compact ? theme.textTheme.titleLarge : heading)
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              action,
            ],
          ),
          if (atlas) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
          ],
        ],
      ),
    );
  }
}

/// One short product name and one fixed action need no second toolbar row.
/// The accessible compact presentation uses normal label typography with the
/// complete system scaler; it neither fits down nor hides the name.
class _CompactBrandBar extends StatelessWidget {
  const _CompactBrandBar({required this.action});

  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                header: true,
                child: Material(
                  animationDuration: Duration.zero,
                  borderRadius: BorderRadius.circular(999),
                  color: cs.surfaceContainerHigh,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        kAppName, // l10n-exempt: app brand
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          action,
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
  const _StatusSwitch({
    required this.child,
    required this.duration,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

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
        alignment: alignment,
        children: [
          for (final outgoing in previous)
            ExcludeSemantics(child: IgnorePointer(child: outgoing)),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        // Announce the current state from the first frame; outgoing frames
        // are excluded from semantics in the layout builder above.
        alwaysIncludeSemantics: true,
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
