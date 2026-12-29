import 'dart:async';

import 'package:flutter/material.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/subscription_controller.dart';
import '../../../models/home_state.dart';
import '../../../services/chains/chain_trouble_state.dart';
import '../../../services/core_reject/core_reject_state.dart';
import '../../../services/core_stop_notice.dart';
import '../../../services/crash_banner_state.dart';
import '../../../services/crash_share.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../owner_navigation.dart';
import '../core_reject_ui.dart';
import '../home_dialogs.dart';
import 'app_banner.dart';

/// Blocking and actionable diagnostics are not replaced with silent toasts.
/// Successful rule/feed updates are deliberately not part of this stack.
class HomeConnectionNotices extends StatelessWidget {
  const HomeConnectionNotices({
    super.key,
    required this.controller,
    required this.subController,
    required this.state,
    required this.onRebuild,
    this.blockingOnly,
    this.attemptFailure,
    this.onRetry,
    this.canConfirmStop,
  });

  final HomeController controller;
  final SubscriptionController subController;
  final HomeState state;
  final Future<void> Function() onRebuild;

  /// The dashboard puts blocking failures above the route; non-blocking
  /// notices remain readable after the primary action and telemetry.
  final bool? blockingOnly;
  final UiMsg? attemptFailure;
  final ValueChanged<BuildContext>? onRetry;
  final bool Function()? canConfirmStop;

  static bool _blocking(AppBanner banner) =>
      banner.key == 'core_stopped' || banner.key == 'config_load_error';

  Future<void> _shareCrash() async {
    final report = CrashBannerState.I.pending;
    if (report == null) return;
    await shareCrashReport(report);
    await CrashBannerState.I.markShown();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      CrashBannerState.I,
      CoreRejectState.I,
      ChainTroubleState.I,
      CoreStopNotice.I,
    ]),
    builder: (context, _) {
      final banners = activeBanners(
        state,
        configDirty: subController.configDirtyVisible,
        busy: subController.busy,
        crashPending: CrashBannerState.I.pending != null,
        coreRejected: CoreRejectState.I.bannerVisible
            ? CoreRejectState.I.bannerNodes
            : const [],
        chainTroubles: ChainTroubleState.I.visible,
        coreStop: CoreStopNotice.I.message,
        actions: BannerActions(
          onDismissCoreStop: () => CoreStopNotice.I.dismiss(),
          onRebuild: () => unawaited(onRebuild()),
          onConfirmStop: () => unawaited(
            confirmStop(context, controller, state, canConfirm: canConfirmStop),
          ),
          onClearError: controller.clearError,
          onShareCrash: () => unawaited(_shareCrash()),
          onDismissCrash: () => unawaited(CrashBannerState.I.markShown()),
          onShowCoreRejected: () => unawaited(
            showCoreRejectList(
              context,
              CoreRejectState.I.bannerNodes,
              subController: subController,
            ),
          ),
          onDismissCoreRejected: CoreRejectState.I.dismissBanner,
          onOpenChain: (tag) => unawaited(
            openTagOwner(
              context,
              tag,
              subController: subController,
              homeController: controller,
              onOwnerNotFound: () {},
            ),
          ),
          onDismissChainTroubles: () =>
              unawaited(ChainTroubleState.I.dismiss()),
        ),
      );
      final blocking = blockingOnly;
      final failureTitle = const ErrMsg(ErrKey.failedToStartVpn).render();
      final failureMessage = attemptFailure?.render();
      final visible = [
        if (attemptFailure != null &&
            !state.tunnelUp &&
            !CoreStopNotice.I.active &&
            blocking != false)
          AppBanner(
            key: 'hero_start_failed',
            title: failureMessage == failureTitle ? '' : failureTitle,
            message: failureMessage!,
            icon: Icons.error_outline,
            palette: BannerPalette.error,
            actionLabel: onRetry == null ? '' : getLocalText.s('Try again'),
            onGuardedAction: onRetry,
          ),
        for (final banner in banners)
          if (blocking == null || _blocking(banner) == blocking) banner,
      ];
      return BannerStack(banners: visible);
    },
  );
}
