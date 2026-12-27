import 'package:flutter/widgets.dart';

import '../../models/theme_feedback.dart';
import '../../services/theme_studio/theme_feedback_dispatcher.dart';

/// Explicit, local audition only. Merely building a specimen is never an
/// audition; draft preparation never dispatches feedback.
abstract interface class ThemeFeedbackPreviewService {
  Future<void> prepare({required Map<String, ThemeFeedbackClip> clips});
  Future<ThemeFeedbackDispatchResult> audition({
    required ThemeFeedbackCue cue,
    required Map<String, ThemeFeedbackClip> clips,
  });
  void stop();
}

class ThemeFeedbackPreviewScope extends InheritedWidget {
  const ThemeFeedbackPreviewScope({
    super.key,
    required this.service,
    required super.child,
  });

  final ThemeFeedbackPreviewService service;

  static ThemeFeedbackPreviewService? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ThemeFeedbackPreviewScope>()
      ?.service;

  @override
  bool updateShouldNotify(ThemeFeedbackPreviewScope oldWidget) =>
      oldWidget.service != service;
}
