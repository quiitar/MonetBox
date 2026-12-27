import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/blocks.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'update_status_row.dart';
import '../../changelog_screen.dart';

/// The same update panel is reachable from Settings and from an update alert.
/// Opening the passive Settings entry does not initiate a network request.
Future<void> showUpdateStatusSheet(
  BuildContext context, {
  bool checkOnOpen = false,
}) => showExpressiveBottomSheet<void>(
  context: context,
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.only(
      bottom: 12,
    ), // bottom-inset: handled — the shared modal supplies SafeArea.
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BlockTitle(getLocalText.s('Updates')),
        UpdateStatusRow(checkOnOpen: checkOnOpen),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ChangelogEntry(key: ValueKey('update-changelog-entry')),
        ),
      ],
    ),
  ),
);
