import 'dart:io';

import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';

import 'theme_wav_cases.dart' show makeWav;

Future<void> checkFeedbackRepository() async {
  final root = await Directory.systemTemp.createTemp('theme-feedback-assets-');
  try {
    final clip = await PortableThemeCodec.decodeSound(makeWav(samples: 12000));
    final profile =
        (await PortableThemeCodec.decode(
          File(
            'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
          ).readAsBytesSync(),
        )).copyWith(
          feedback: ThemeFeedback(
            defaults: ThemeFeedbackCue(
              sound: ThemeFeedbackSound.clip(clip.sha256, volumePermille: 500),
            ),
            clips: {clip.sha256: clip},
          ),
        );
    final repo = ThemeProfileRepository(
      root,
      validator: PortableThemeCodec.decode,
    );
    final first = await repo.saveNew(profile);
    final next = await repo.saveRevision(
      first,
      profile.copyWith(name: 'Second revision'),
    );
    final wav = File('${root.path}/blobs/${clip.sha256}.wav');
    if (!await wav.exists() || await wav.length() != clip.bytes) {
      throw StateError('missing exact private WAV blob');
    }
    final manifest = File(
      '${root.path}/revisions/${first.profileId}-${first.revisionSha256}.json',
    );
    if ((await manifest.readAsString()).contains(clip.data)) {
      throw StateError('duplicated media in revision manifest');
    }
    final reopened = ThemeProfileRepository(
      root,
      validator: PortableThemeCodec.decode,
    );
    if ((await reopened.prepareRestore(first)).profile != profile) {
      throw StateError('old revision lost');
    }
    await reopened.archive(next);
    if ((await reopened.prepareRestore(next)).profile.feedback !=
        profile.feedback) {
      throw StateError('pinned archived audio lost');
    }
    final blobCount = await Directory(
      '${root.path}/blobs',
    ).list().where((file) => file.path.endsWith('.wav')).length;
    if (blobCount != 1) throw StateError('clip not deduplicated');
    final bytes = await wav.readAsBytes();
    bytes[bytes.length - 1] ^= 1;
    await wav.writeAsBytes(bytes);
    try {
      await reopened.prepareRestore(first);
    } on ThemeStorageException catch (error) {
      if (error.failure == ThemeStorageFailure.corruptStore) return;
      rethrow;
    }
    throw StateError('tampered clip was accepted');
  } finally {
    await root.delete(recursive: true);
  }
}

Future<void> main() async {
  await checkFeedbackRepository();
  stdout.writeln(
    'PASS v3 clips exact private storage, deduplication, historical archive and corruption',
  );
}
