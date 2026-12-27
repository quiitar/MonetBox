import 'package:flutter/material.dart';

import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/blocks.dart';

/// Subscription preferences link to the same device profile as Settings.
class SubscriptionsTab extends StatelessWidget {
  const SubscriptionsTab({
    super.key,
    required this.loaded,
    required this.padding,
    required this.autoUpdateSubs,
    required this.onAutoUpdateSubsChanged,
    required this.autoUpdateDisabledSubs,
    required this.onAutoUpdateDisabledSubsChanged,
    required this.onOpenDeviceProfile,
  });

  final bool loaded;
  final EdgeInsets padding;
  final bool autoUpdateSubs;
  final ValueChanged<bool> onAutoUpdateSubsChanged;
  final bool autoUpdateDisabledSubs;
  final ValueChanged<bool> onAutoUpdateDisabledSubsChanged;
  final VoidCallback onOpenDeviceProfile;

  @override
  Widget build(BuildContext context) => ListView(
    padding: padding,
    children: [
      BlockTitle(getLocalText.s('Auto-update')),
      Block(
        margin: EdgeInsets.zero,
        children: [
          SwitchListTile(
            title: Text(getLocalText.s('Auto-update subscriptions')),
            subtitle: Text(
              getLocalText.s(
                'Refresh on app start, after VPN connects, and periodically. Manual ⟳ works regardless.',
              ),
            ),
            secondary: const Icon(Icons.cloud_sync_outlined),
            value: autoUpdateSubs,
            onChanged: loaded
                ? (value) {
                    HapticService.I.onSelection();
                    onAutoUpdateSubsChanged(value);
                  }
                : null,
          ),
          SwitchListTile(
            title: Text(getLocalText.s('Update disabled subscriptions')),
            subtitle: Text(
              getLocalText.s(
                'Keep the node list of switched-off subscriptions fresh, so it is not stale when you switch one back on. Their nodes stay out of the config either way.',
              ),
            ),
            secondary: const Icon(Icons.cloud_off_outlined),
            value: autoUpdateDisabledSubs,
            onChanged: loaded && autoUpdateSubs
                ? (value) {
                    HapticService.I.onSelection();
                    onAutoUpdateDisabledSubsChanged(value);
                  }
                : null,
          ),
        ],
      ),
      BlockTitle(getLocalText.s('Fetch identity')),
      Block(
        margin: EdgeInsets.zero,
        children: [
          BlockRow(
            title: getLocalText.s('Device profile (HWID)'),
            leading: const Icon(Icons.fingerprint_rounded),
            trailing: const Icon(Icons.chevron_right_rounded),
            enabled: loaded,
            onTap: loaded ? onOpenDeviceProfile : null,
          ),
        ],
      ),
    ],
  );
}
