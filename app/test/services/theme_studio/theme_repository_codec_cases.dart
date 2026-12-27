import 'dart:io';

import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';

Future<void> checkRepositoryPortableRoundTrip(String fixture) async {
  final root = await Directory.systemTemp.createTemp('monetbox-profile-codec-');
  try {
    final bytes = await File(
      'test/fixtures/theme_studio/$fixture',
    ).readAsBytes();
    final profile = await PortableThemeCodec.decode(bytes);
    final repo = ThemeProfileRepository(
      root,
      validator: PortableThemeCodec.decode,
    );
    final ref = await repo.saveNew(profile);
    final reopened = ThemeProfileRepository(
      root,
      validator: PortableThemeCodec.decode,
    );
    final saved = (await reopened.loadRevision(ref)).profile;
    if (saved != profile ||
        saved.wireSchemaVersion != profile.wireSchemaVersion) {
      throw StateError('Portable schema/values lost in storage roundtrip');
    }
    final exported = await PortableThemeCodec.encode(saved);
    if (await PortableThemeCodec.decode(exported) != profile) {
      throw StateError('Stored revision cannot be re-exported');
    }
    if ((await reopened.prepareApply(ref)).profile != profile) {
      throw StateError('Prepared revision differs');
    }
  } finally {
    await root.delete(recursive: true);
  }
}

const repositoryCodecFixtures = [
  'harbor-glass.monettheme',
  'harbor-glass-background.monettheme',
  'harbor-glass-studio-v2.monettheme',
];

Future<void> main() async {
  for (final fixture in repositoryCodecFixtures) {
    await checkRepositoryPortableRoundTrip(fixture);
    stdout.writeln('PASS $fixture');
  }
}
