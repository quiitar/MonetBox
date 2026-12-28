import '../../models/theme_feedback.dart';
import '../../services/l10n/locale_controller.dart';

/// Canonical UI labels, independent of user-defined cosmetic aliases.
String studioFeedbackActionLabel(
  ThemeFeedbackAction action,
) => switch (action) {
  ThemeFeedbackAction.navGeneric => getLocalText.s('Other navigation controls'),
  ThemeFeedbackAction.navHome => getLocalText.s('Open Home tab'),
  ThemeFeedbackAction.navServers => getLocalText.s('Open Servers tab'),
  ThemeFeedbackAction.navSettings => getLocalText.s('Open Settings tab'),
  ThemeFeedbackAction.navRoutes => getLocalText.s('Open Routes tab'),
  ThemeFeedbackAction.homeGeneric => getLocalText.s('Other Home controls'),
  ThemeFeedbackAction.homeConnect => getLocalText.s('Connect'),
  ThemeFeedbackAction.homeCancel => getLocalText.s('Cancel connection'),
  ThemeFeedbackAction.homeDisconnect => getLocalText.s('Disconnect'),
  ThemeFeedbackAction.homeStop => getLocalText.s('Stop connection'),
  ThemeFeedbackAction.homeConnected => getLocalText.s('Connection established'),
  ThemeFeedbackAction.homeDisconnected => getLocalText.s(
    'Connection terminated',
  ),
  ThemeFeedbackAction.homeRoutePicker => getLocalText.s('Open route picker'),
  ThemeFeedbackAction.homeSelectRoute => getLocalText.s('Select route'),
  ThemeFeedbackAction.homePingTest => getLocalText.s('Run ping test'),
  ThemeFeedbackAction.homeRoutingMode => getLocalText.s('Select routing mode'),
  ThemeFeedbackAction.homeTrafficDetails => getLocalText.s(
    'Open traffic details',
  ),
  ThemeFeedbackAction.homeConnectionTools => getLocalText.s(
    'Open connection tools',
  ),
  ThemeFeedbackAction.serversGeneric => getLocalText.s('Other server controls'),
  ThemeFeedbackAction.serversNodesTab => getLocalText.s('Open Nodes tab'),
  ThemeFeedbackAction.serversSourcesTab => getLocalText.s('Open Sources tab'),
  ThemeFeedbackAction.serversSearch => getLocalText.s('Search servers'),
  ThemeFeedbackAction.serversFilter => getLocalText.s('Filter servers'),
  ThemeFeedbackAction.sourceAdd => getLocalText.s('Add servers'),
  ThemeFeedbackAction.sourceImportLink => getLocalText.s(
    'Import subscription link',
  ),
  ThemeFeedbackAction.sourceImportClipboard => getLocalText.s(
    'Import subscription from clipboard',
  ),
  ThemeFeedbackAction.sourceImportQr => getLocalText.s(
    'Import subscription QR code',
  ),
  ThemeFeedbackAction.sourceRefreshOne => getLocalText.s(
    'Refresh one subscription',
  ),
  ThemeFeedbackAction.sourceRefreshAll => getLocalText.s(
    'Refresh all subscriptions',
  ),
  ThemeFeedbackAction.sourceToggle => getLocalText.s('Toggle subscription'),
  ThemeFeedbackAction.sourceDetail => getLocalText.s(
    'Open subscription details',
  ),
  ThemeFeedbackAction.sourceMenu => getLocalText.s('Open subscription menu'),
  ThemeFeedbackAction.sourceEdit => getLocalText.s('Edit subscription'),
  ThemeFeedbackAction.sourceReorder => getLocalText.s('Reorder subscriptions'),
  ThemeFeedbackAction.nodeSelect => getLocalText.s('Select node'),
  ThemeFeedbackAction.nodeAutoSelect => getLocalText.s('Auto-select node'),
  ThemeFeedbackAction.nodeDetail => getLocalText.s('Open node details'),
  ThemeFeedbackAction.nodePing => getLocalText.s('Test one node latency'),
  ThemeFeedbackAction.nodePingAll => getLocalText.s('Test all node latencies'),
  ThemeFeedbackAction.nodeMenu => getLocalText.s('Open node menu'),
  ThemeFeedbackAction.settingsGeneric => getLocalText.s(
    'Other settings controls',
  ),
  ThemeFeedbackAction.settingsAppearance => getLocalText.s(
    'Open appearance settings',
  ),
  ThemeFeedbackAction.settingsStudio => getLocalText.s('Open Theme Studio'),
  ThemeFeedbackAction.settingsDevice => getLocalText.s('Open device profile'),
  ThemeFeedbackAction.settingsAdapters => getLocalText.s(
    'Open community adapters',
  ),
  ThemeFeedbackAction.settingsConnection => getLocalText.s(
    'Open connection settings',
  ),
  ThemeFeedbackAction.settingsRouting => getLocalText.s(
    'Open routing settings',
  ),
  ThemeFeedbackAction.settingsAdvanced => getLocalText.s(
    'Open advanced settings',
  ),
  ThemeFeedbackAction.settingsDiagnostics => getLocalText.s('Open diagnostics'),
  ThemeFeedbackAction.settingsAppearanceMode => getLocalText.s(
    'Select appearance mode',
  ),
  ThemeFeedbackAction.settingsAccent => getLocalText.s('Select accent color'),
  ThemeFeedbackAction.settingsDynamicColor => getLocalText.s(
    'Toggle device colors',
  ),
  ThemeFeedbackAction.settingsUpdateChannel => getLocalText.s(
    'Select update channel',
  ),
  ThemeFeedbackAction.deviceCopyHwid => getLocalText.s('Copy HWID'),
  ThemeFeedbackAction.deviceImportHwid => getLocalText.s('Import HWID'),
  ThemeFeedbackAction.deviceRegenerateHwid => getLocalText.s('Regenerate HWID'),
  ThemeFeedbackAction.deviceHeadersExpand => getLocalText.s(
    'Expand device headers',
  ),
  ThemeFeedbackAction.adaptersRefresh => getLocalText.s(
    'Refresh adapter catalog',
  ),
  ThemeFeedbackAction.adaptersSelect => getLocalText.s('Select adapter'),
  ThemeFeedbackAction.adaptersDetail => getLocalText.s('Open adapter details'),
  ThemeFeedbackAction.changelogVersion => getLocalText.s(
    'Select changelog version',
  ),
  ThemeFeedbackAction.studioGeneric => getLocalText.s('Other Studio controls'),
  ThemeFeedbackAction.studioCreate => getLocalText.s('Create theme'),
  ThemeFeedbackAction.studioImport => getLocalText.s('Import theme'),
  ThemeFeedbackAction.studioExport => getLocalText.s('Export theme'),
  ThemeFeedbackAction.studioApply => getLocalText.s('Apply theme'),
  ThemeFeedbackAction.studioSave => getLocalText.s('Save theme'),
  ThemeFeedbackAction.studioReset => getLocalText.s('Reset theme'),
  ThemeFeedbackAction.studioUndo => getLocalText.s('Undo theme edit'),
  ThemeFeedbackAction.studioRedo => getLocalText.s('Redo theme edit'),
  ThemeFeedbackAction.studioPreview => getLocalText.s('Open theme preview'),
  ThemeFeedbackAction.studioCompare => getLocalText.s(
    'Compare theme appearance',
  ),
  ThemeFeedbackAction.studioSelectTheme => getLocalText.s('Select saved theme'),
  ThemeFeedbackAction.studioSelectComponent => getLocalText.s(
    'Select theme component',
  ),
  ThemeFeedbackAction.studioEditField => getLocalText.s('Edit theme field'),
  ThemeFeedbackAction.studioBrowseCommunity => getLocalText.s(
    'Browse community themes',
  ),
  ThemeFeedbackAction.overlaysGeneric => getLocalText.s(
    'Other overlay controls',
  ),
  ThemeFeedbackAction.overlaysSheetOpen => getLocalText.s('Open bottom sheet'),
  ThemeFeedbackAction.overlaysSheetDismiss => getLocalText.s(
    'Dismiss bottom sheet',
  ),
  ThemeFeedbackAction.overlaysSheetTab => getLocalText.s(
    'Select bottom sheet tab',
  ),
  ThemeFeedbackAction.overlaysMenuSelect => getLocalText.s('Choose menu item'),
  ThemeFeedbackAction.overlaysDialogCancel => getLocalText.s('Cancel dialog'),
  ThemeFeedbackAction.commonGeneric => getLocalText.s('Other common controls'),
  ThemeFeedbackAction.commonTap => getLocalText.s('Tap a control'),
  ThemeFeedbackAction.commonLongPress => getLocalText.s('Long-press a control'),
  ThemeFeedbackAction.commonSwitch => getLocalText.s('Toggle a switch'),
  ThemeFeedbackAction.commonRadio => getLocalText.s('Choose a radio option'),
  ThemeFeedbackAction.commonCheckbox => getLocalText.s('Toggle a checkbox'),
  ThemeFeedbackAction.commonSlider => getLocalText.s('Commit slider edit'),
  ThemeFeedbackAction.commonExpand => getLocalText.s('Expand or collapse'),
  ThemeFeedbackAction.commonBack => getLocalText.s('Go back'),
  ThemeFeedbackAction.commonCopy => getLocalText.s('Copy value'),
  ThemeFeedbackAction.commonPicker => getLocalText.s('Open value picker'),
  ThemeFeedbackAction.commonMenu => getLocalText.s('Open a menu'),
  ThemeFeedbackAction.commonSubmit => getLocalText.s('Submit field'),
};

String studioFeedbackGroupLabel(ThemeFeedbackGroup group) => switch (group) {
  ThemeFeedbackGroup.navigation => getLocalText.s('Navigation'),
  ThemeFeedbackGroup.home => getLocalText.s('Home'),
  ThemeFeedbackGroup.servers => getLocalText.s('Servers'),
  ThemeFeedbackGroup.settings => getLocalText.s('Settings'),
  ThemeFeedbackGroup.studio => getLocalText.s('Theme Studio'),
  ThemeFeedbackGroup.overlays => getLocalText.s('Overlays and menus'),
  ThemeFeedbackGroup.common => getLocalText.s('Common controls'),
};

List<ThemeFeedbackAction> studioFeedbackSearch(
  String query,
  ThemeFeedbackGroup? group,
) {
  final tokens = query.toLowerCase().trim().split(RegExp(r'\s+'));
  return [
    for (final action in ThemeFeedbackAction.values)
      if ((group == null || action.group == group) &&
          tokens.every(
            (token) =>
                '${studioFeedbackActionLabel(action)} ${studioFeedbackGroupLabel(action.group)}'
                    .toLowerCase()
                    .contains(token),
          ))
        action,
  ];
}
