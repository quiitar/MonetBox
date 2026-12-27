// Pure Dart filesystem cases. Flutter wrapper runs these in CI as well.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';

import '../../models/theme_profile_cases.dart' as fixtures;

final _sample = ThemeProfile.fromJson(fixtures.fixture());
final _image = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
);
final _imageDigest = sha256.convert(_image).toString();
final _withMedia = _sample.copyWith(
  light: _sample.light.copyWith(
    background: ThemeBackground(
      mimeType: 'image/png',
      bytes: _image.length,
      sha256: _imageDigest,
      width: 1,
      height: 1,
      data: base64Encode(_image),
    ),
  ),
);

// Deliberately narrow test verifier. Real app must inject the strict portable
// codec and validate each mode before Apply. This only isolates repository I/O.
Future<ThemeProfile> _verify(Uint8List bytes) async {
  final parsed = ThemeProfile.fromJson(
    (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>(),
  );
  for (final variant in [parsed.light, parsed.dark, parsed.amoled]) {
    final background = variant?.background;
    if (background != null && background.data != base64Encode(_image)) {
      throw const FormatException('rejected');
    }
  }
  return parsed;
}

void _check(bool value, String label) {
  if (!value) throw StateError(label);
}

Future<void> _reject(
  Future<Object?> Function() op,
  ThemeStorageFailure expected,
) async {
  try {
    await op();
  } on ThemeStorageException catch (error) {
    _check(
      error.failure == expected,
      'Expected $expected but got ${error.failure}',
    );
    return;
  }
  throw StateError('Expected $expected');
}

Future<void> _test(
  Future<void> Function(Directory root, ThemeProfileRepository repo) body,
) async {
  final root = await Directory.systemTemp.createTemp('monetbox-theme-repo-');
  try {
    await body(root, ThemeProfileRepository(root, validator: _verify));
  } finally {
    await root.delete(recursive: true);
  }
}

final repositoryCases = <String, Future<void> Function()>{
  'empty library is read-only, save and restart round-trip': () =>
      _test((root, repo) async {
        _check((await repo.listProfiles()).profiles.isEmpty, 'empty');
        _check(await root.list().isEmpty, 'read created files');
        final ref = await repo.saveNew(_sample);
        final reopened = ThemeProfileRepository(root, validator: _verify);
        _check(
          (await reopened.listProfiles()).profiles.single.ref == ref,
          'visible ref',
        );
        _check(
          (await reopened.loadRevision(ref)).profile == _sample,
          'stored profile',
        );
      }),
  'media is stored once as immutable verified digest blob, separate manifest':
      () => _test((root, repo) async {
        final ref = await repo.saveNew(_withMedia);
        final dup = await repo.duplicate(ref, name: 'Other theme');
        _check(ref.profileId != dup.profileId, 'duplicate shares ID');
        final files = await root
            .list(recursive: true)
            .where((f) => f is File)
            .cast<File>()
            .toList();
        final blobs = files.where((f) => f.path.endsWith('/$_imageDigest.png'));
        _check(blobs.length == 1, 'content address dedup');
        _check(
          base64Encode(await blobs.single.readAsBytes()) ==
              base64Encode(_image),
          'exact bytes',
        );
        final rev = files.singleWhere(
          (f) =>
              f.path.endsWith('/${ref.profileId}-${ref.revisionSha256}.json'),
        );
        _check(
          !(await rev.readAsString()).contains(base64Encode(_image)),
          'embedded media',
        );
        _check(
          (await repo.loadRevision(ref)).profile == _withMedia,
          'reconstructed media',
        );
        await blobs.single.writeAsBytes(Uint8List(_image.length));
        await _reject(
          () => repo.loadRevision(ref),
          ThemeStorageFailure.corruptStore,
        );
      }),
  'update is CAS and pinned revision survives archive/restart': () => _test((
    root,
    repo,
  ) async {
    final old = await repo.saveNew(_sample);
    final newProfile = _sample.copyWith(name: 'A revision');
    final current = await repo.saveRevision(old, newProfile);
    _check(
      old.profileId == current.profileId && old != current,
      'distinct revisions',
    );
    await _reject(
      () => repo.saveRevision(old, newProfile),
      ThemeStorageFailure.staleRevision,
    );
    _check(
      (await repo.loadRevision(old)).profile == _sample,
      'old pinned revision',
    );
    await repo.archive(current);
    final reopened = ThemeProfileRepository(root, validator: _verify);
    _check((await reopened.listProfiles()).profiles.isEmpty, 'archived hidden');
    _check(
      (await reopened.loadRevision(old)).profile == _sample,
      'old survived archive',
    );
    _check(
      (await reopened.loadRevision(current)).profile == newProfile,
      'latest survived archive',
    );
    await _reject(
      () => reopened.saveRevision(current, _sample),
      ThemeStorageFailure.staleRevision,
    );
  }),
  'required verifier rejection never writes or publishes': () =>
      _test((root, _) async {
        final repo = ThemeProfileRepository(
          root,
          validator: (_) async =>
              throw const FormatException('secret raw data'),
        );
        await _reject(
          () => repo.saveNew(_sample),
          ThemeStorageFailure.invalidProfile,
        );
        _check(await root.list().isEmpty, 'rejected save wrote bytes');
      }),
  'loaded data requires verifier again, not just digest': () =>
      _test((root, repo) async {
        final ref = await repo.saveNew(_sample);
        final reopened = ThemeProfileRepository(
          root,
          validator: (_) async => throw const FormatException('secret'),
        );
        await _reject(
          () => reopened.loadRevision(ref),
          ThemeStorageFailure.corruptStore,
        );
      }),
  'index failure leaves previous selection and uncommitted revision unreachable':
      () => _test((root, repo) async {
        final old = await repo.saveNew(_sample);
        final failing = ThemeProfileRepository(
          root,
          validator: _verify,
          writer: _FailIndexWriter(),
        );
        await _reject(
          () =>
              failing.saveRevision(old, _sample.copyWith(name: 'Interrupted')),
          ThemeStorageFailure.writeFailed,
        );
        final reopened = ThemeProfileRepository(root, validator: _verify);
        _check(
          (await reopened.listProfiles()).profiles.single.ref == old,
          'old index intact',
        );
        final paths = await Directory('${root.path}/revisions').list().toList();
        final orphan = paths.singleWhere(
          (f) => !f.path.contains(old.revisionSha256),
        );
        final orphanSha = orphan.path
            .split('/')
            .last
            .split('-')
            .last
            .split('.')
            .first;
        await _reject(
          () =>
              reopened.loadRevision(ThemeProfileRef(old.profileId, orphanSha)),
          ThemeStorageFailure.missingRevision,
        );
      }),
  'corrupt index falls back read-only, never overwrites evidence': () =>
      _test((root, repo) async {
        final old = await repo.saveNew(_sample);
        await repo.saveRevision(old, _sample.copyWith(name: 'New'));
        final index = File('${root.path}/index.json');
        await index.writeAsString('{"schemaVersion":1,"schemaVersion":2}');
        final reopened = ThemeProfileRepository(root, validator: _verify);
        final library = await reopened.listProfiles();
        _check(
          library.recoveredIndex && library.profiles.single.ref == old,
          'last-good backup warning',
        );
        await _reject(
          () => reopened.saveNew(_sample),
          ThemeStorageFailure.corruptStore,
        );
        _check(
          await index.readAsString() == '{"schemaVersion":1,"schemaVersion":2}',
          'evidence rewritten',
        );
      }),
  'byte quota counts retained/orphan assets before writes': () =>
      _test((root, repo) async {
        final blobDir = await Directory('${root.path}/blobs').create();
        final file = await File(
          '${blobDir.path}/${'a' * 64}.png',
        ).open(mode: FileMode.write);
        await file.truncate(ThemeProfileRepository.maxLibraryBytes);
        await file.close();
        await _reject(
          () => repo.saveNew(_sample),
          ThemeStorageFailure.quotaExceeded,
        );
        _check(
          !(await File('${root.path}/index.json').exists()),
          'over-quota write',
        );
      }),
  'two handles serialize CAS and never overwrite each other': () => _test((
    root,
    repo,
  ) async {
    final old = await repo.saveNew(_sample);
    final second = ThemeProfileRepository(root, validator: _verify);
    Future<bool> update(ThemeProfileRepository service, String title) async {
      try {
        await service.saveRevision(old, _sample.copyWith(name: title));
        return true;
      } on ThemeStorageException catch (error) {
        _check(
          error.failure == ThemeStorageFailure.staleRevision,
          'CAS status',
        );
        return false;
      }
    }

    final outcomes = await Future.wait([
      update(repo, 'One'),
      update(second, 'Two'),
    ]);
    _check(
      outcomes.where((success) => success).length == 1,
      'competing commits',
    );
    _check(
      (await repo.listProfiles()).profiles.single.name == 'One',
      'ordered winner',
    );
  }),
  'postcommit uncertainty is explicit; never claim rollback': () =>
      _test((root, repo) async {
        final old = await repo.saveNew(_sample);
        final service = ThemeProfileRepository(
          root,
          validator: _verify,
          writer: _UncertainIndexWriter(),
        );
        await _reject(
          () => service.saveRevision(old, _sample.copyWith(name: 'Committed')),
          ThemeStorageFailure.commitUncertain,
        );
        final library = await repo.listProfiles();
        _check(
          library.profiles.single.name == 'Committed',
          'committed index not rolled back',
        );
        _check(
          (await repo.loadRevision(old)).profile == _sample,
          'old revision retained',
        );
      }),
  'linked storage root is rejected on reads and writes': () =>
      _test((root, repo) async {
        final ref = await repo.saveNew(_sample);
        final other = await Directory.systemTemp.createTemp(
          'monetbox-linked-repo-',
        );
        try {
          final linked = Link('${other.path}/library');
          await linked.create(root.path);
          final service = ThemeProfileRepository(
            Directory(linked.path),
            validator: _verify,
          );
          await _reject(
            () => service.loadRevision(ref),
            ThemeStorageFailure.corruptStore,
          );
          await _reject(
            () => service.saveNew(_sample),
            ThemeStorageFailure.corruptStore,
          );
        } finally {
          await other.delete(recursive: true);
        }
      }),
  'ref rejects traversal, uppercase and nonexact length': () async {
    for (final id in ['../${'a' * 29}', 'A' * 32, '${'a' * 32}\n']) {
      try {
        ThemeProfileRef(id, 'a' * 64);
      } on ThemeStorageException catch (e) {
        _check(
          e.failure == ThemeStorageFailure.invalidReference,
          'wrong failure',
        );
        continue;
      }
      throw StateError('invalid ref accepted');
    }
  },
};

class _FailIndexWriter extends ThemeAtomicFileWriter {
  @override
  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) {
    if (file.path.endsWith('/index.json')) {
      throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
    }
    return super.write(file, bytes, beforeCommit: beforeCommit);
  }
}

class _UncertainIndexWriter extends ThemeAtomicFileWriter {
  @override
  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) async {
    await super.write(file, bytes, beforeCommit: beforeCommit);
    if (file.path.endsWith('/index.json')) {
      throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
    }
  }
}

Future<void> main() async {
  for (final item in repositoryCases.entries) {
    await item.value();
    stdout.writeln('PASS ${item.key}');
  }
}
