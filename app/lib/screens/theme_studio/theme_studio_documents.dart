import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'theme_studio_services.dart';

Future<StudioExportReceipt?> exportStudioProfile(
  BuildContext context,
  StudioPortableActions portable,
  ThemeProfile profile,
) async {
  final target = await showExpressiveBottomSheet<StudioExportTarget>(
    context: context,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(
          16,
        ), // bottom-inset: handled — shared modal supplies SafeArea.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              getLocalText.s('Export theme'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              profile.feedback.isEmpty
                  ? getLocalText.s(
                      'The .monettheme file contains only appearance settings and any wallpaper in this theme.',
                    )
                  : getLocalText.s(
                      'This export includes the theme’s proposed feedback and its short audio clips. Your local approval and device settings are never exported.',
                    ),
            ),
            if (!profile.feedback.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                getLocalText.s(
                  r'Included WAV clips: %d',
                  profile.feedback.clips.length,
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (final (target, icon, caption) in [
              (
                StudioExportTarget.saveFile,
                Icons.folder_open_outlined,
                getLocalText.s('Choose save location'),
              ),
              (
                StudioExportTarget.downloads,
                Icons.download_outlined,
                getLocalText.s('Save to Downloads'),
              ),
              (
                StudioExportTarget.share,
                Icons.share_outlined,
                getLocalText.s('Share file'),
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton.icon(
                  key: ValueKey('studio-export-${target.name}'),
                  onPressed: () => Navigator.pop(context, target),
                  icon: Icon(icon),
                  label: Text(caption),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (target == null || !context.mounted) return null;
  final receipt = await portable.exportProfile(profile, target);
  return receipt == StudioExportReceipt.cancelled ? null : receipt;
}

String studioExportMessage(StudioExportReceipt receipt) => switch (receipt) {
  StudioExportReceipt.saved => getLocalText.s('Theme file saved.'),
  StudioExportReceipt.shareSelected => getLocalText.s(
    'Theme handed to the selected app.',
  ),
  StudioExportReceipt.shareUnconfirmed => getLocalText.s(
    'The share result could not be confirmed.',
  ),
  StudioExportReceipt.cancelled => '',
};

String studioDocumentMessage(StudioDocumentException error) =>
    switch (error.failure) {
      StudioDocumentFailure.unavailable => getLocalText.s(
        'This file action is not available on this device.',
      ),
      StudioDocumentFailure.tooLarge => getLocalText.s(
        'This file is too large to open safely.',
      ),
      StudioDocumentFailure.invalid => getLocalText.s(
        'This file is invalid or unsupported.',
      ),
      StudioDocumentFailure.unsupportedPhoto => getLocalText.s(
        'Choose a PNG, JPEG or WebP photo.',
      ),
      StudioDocumentFailure.animatedPhoto => getLocalText.s(
        'Animated photos cannot be used as wallpaper. Choose a still photo.',
      ),
      StudioDocumentFailure.photoDimensions => getLocalText.s(
        'This photo has too many pixels. Choose a smaller version.',
      ),
      StudioDocumentFailure.photoEncoding => getLocalText.s(
        'This photo could not be prepared as wallpaper. Try another one.',
      ),
      StudioDocumentFailure.unsupportedSound => getLocalText.s(
        'Choose a short PCM16 WAV file.',
      ),
      StudioDocumentFailure.soundDuration => getLocalText.s(
        'Choose a sound lasting 20–500 ms.',
      ),
      StudioDocumentFailure.busy => getLocalText.s(
        'Finish the open file action first.',
      ),
      StudioDocumentFailure.failed => getLocalText.s(
        'Could not complete the file action. Try again.',
      ),
    };
