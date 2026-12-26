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
  });

  final HomeController controller;
  final SubscriptionController subController;
  final HomeState state;
  final Future<void> Function() onRebuild;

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
    builder: (context, _) => BannerStack(
      banners: activeBanners(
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
          onConfirmStop: () =>
              confirmStop(context, controller, controller.state),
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
      ),
    ),
  );
}
