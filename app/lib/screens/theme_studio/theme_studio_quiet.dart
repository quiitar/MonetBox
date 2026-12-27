import 'package:flutter/material.dart';

import '../../ui/theme/theme_feedback_scope.dart';

/// Editing and using a mock specimen cannot dispatch the applied theme's cues.
/// Explicit auditions invoke the dedicated root service captured outside this
/// scope; ordinary OS accessibility feedback is not under the theme's control.
class StudioQuiet extends StatelessWidget {
  const StudioQuiet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ButtonStyle quiet(ButtonStyle? style) =>
        (style ?? const ButtonStyle()).copyWith(enableFeedback: false);
    return ThemeFeedbackScope.silent(
      child: Theme(
        data: theme.copyWith(
          filledButtonTheme: FilledButtonThemeData(
            style: quiet(theme.filledButtonTheme.style),
          ),
          textButtonTheme: TextButtonThemeData(
            style: quiet(theme.textButtonTheme.style),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: quiet(theme.outlinedButtonTheme.style),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: quiet(theme.iconButtonTheme.style),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: quiet(theme.elevatedButtonTheme.style),
          ),
          listTileTheme: theme.listTileTheme.copyWith(enableFeedback: false),
        ),
        child: child,
      ),
    );
  }
}
