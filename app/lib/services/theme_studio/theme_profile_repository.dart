import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../models/theme_profile.dart';
import 'canonical_wav.dart';
import 'theme_storage.dart';

export 'theme_storage.dart'
    show
        ThemeProfileRef,
        ThemeStorageException,
        ThemeStorageFailure,
        ThemeAtomicFileWriter;

typedef ThemeProfileValidator = Future<ThemeProfile> Function(Uint8List bytes);

final class ThemeProfileSummary {
  const ThemeProfileSummary(this.ref, this.name);
  final ThemeProfileRef ref;
  final String name;
}

final class ThemeProfileLibrary {
  ThemeProfileLibrary(
    List<ThemeProfileSummary> profiles, {
    required this.recoveredIndex,
  }) : profiles = List.unmodifiable(profiles);
  final List<ThemeProfileSummary> profiles;

  /// A verified last-good index was found; library is read-only until repair.
  /// Never overwrite the invalid primary automatically.
  final bool recoveredIndex;
}

final class ThemeProfileRecord {
  const ThemeProfileRecord(this.ref, this.profile);
  final ThemeProfileRef ref;
  final ThemeProfile profile;
}

/// Proof that the *indexed immutable revision* and each of its media bytes
/// were read back and verified by the configured strict codec.
final class VerifiedThemeRevision {
  const VerifiedThemeRevision._(this.record);
  final ThemeProfileRecord record;
  ThemeProfileRef get ref => record.ref;
  ThemeProfile get profile => record.profile;
}

/// Private, global immutable library. Workspaces hold only a pinned ref.
/// [validator] is mandatory: structural models alone do not prove media
/// integrity or a valid portable document. The production composition root
/// injects the independent strict portable codec.
final class ThemeProfileRepository {
  ThemeProfileRepository(
    Directory root, {
    required ThemeProfileValidator validator,
    ThemeAtomicFileWriter writer = const ThemeAtomicFileWriter(),
  }) : _root = root.absolute,
       _validator = validator,
       _writer = writer;

  static const maxProfiles = 100; // Includes archived IDs.
  static const maxRevisions = 2048; // Includes all pinned/retired revisions.
  static const maxLibraryBytes = 128 * 1024 * 1024;
  static const _maxIndexBytes = 256 * 1024;
  static const _maxRevisionBytes = 16 * 1024; // Exact legacy manifest limit.
  static const _maxFeedbackRevisionBytes = 128 * 1024;
  static int _manifestLimit(int schema) =>
      schema == ThemeProfile.feedbackSchemaVersion
      ? _maxFeedbackRevisionBytes
      : _maxRevisionBytes;
  static int _portableLimit(int schema) =>
      schema == ThemeProfile.feedbackSchemaVersion
      ? ThemeProfile.maxFeedbackManifestBytes
      : ThemeProfile.maxManifestBytes;

  final Directory _root;
  final ThemeProfileValidator _validator;
  final ThemeAtomicFileWriter _writer;
  static final _queues = <String, Future<void>>{};

  File get _index => File('${_root.path}/index.json');
  File get _backup => File('${_root.path}/index.bak');
  File _manifest(ThemeProfileRef ref) => File(
    '${_root.path}/revisions/${ref.profileId}-${ref.revisionSha256}.json',
  );
  File _blob(String digest) => File('${_root.path}/blobs/$digest.png');
  File _soundBlob(String digest) => File('${_root.path}/blobs/$digest.wav');

  /// All operations for the same process-local root share one queue, even
  /// when two service handles are constructed. No nested lock acquisitions.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final previous = _queues[_root.path] ?? Future<void>.value();
    final result = previous.then((_) async {
      try {
        return await operation();
      } on ThemeStorageException {
        rethrow;
      } catch (_) {
        throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
      }
    });
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _queues[_root.path] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_queues[_root.path], tail)) _queues.remove(_root.path);
      }),
    );
    return result;
  }

  Future<ThemeProfileLibrary> listProfiles() => _serial(() async {
    final index = await _readIndex();
    return ThemeProfileLibrary([
      for (final row in index.rows.values)
        if (!row.archived) ThemeProfileSummary(row.latest, row.name),
    ], recoveredIndex: index.recovered);
  });

  Future<ThemeProfileRecord> loadRevision(ThemeProfileRef ref) =>
      _serial(() => _loadRecord(ref));

  /// Reopen a pointer that was already pinned by a workspace. Archiving or
  /// saving a newer revision must not mutate the identity of that pointer.
  Future<VerifiedThemeRevision> prepareRestore(ThemeProfileRef ref) =>
      _serial(() async => VerifiedThemeRevision._(await _loadRecord(ref)));

  Future<VerifiedThemeRevision> prepareApply(ThemeProfileRef ref) =>
      withVisibleRevision(ref, (verified) async => verified);

  /// Keep visibility and the latest revision stable through a caller's
  /// workspace selection CAS. A prepare-then-commit gap would let an editor
  /// reselect a revision another library handle archived or replaced.
  /// [use] must not call back into this repository's serialized queue.
  Future<T> withVisibleRevision<T>(
    ThemeProfileRef ref,
    Future<T> Function(VerifiedThemeRevision) use,
  ) => _serial(() async {
    _current(await _readWritableIndex(), ref);
    return use(VerifiedThemeRevision._(await _loadRecord(ref)));
  });

  Future<ThemeProfileRef> saveNew(ThemeProfile profile) =>
      _serial(() => _save(profile));

  Future<ThemeProfileRef> saveRevision(
    ThemeProfileRef expected,
    ThemeProfile profile,
  ) => _serial(() => _save(profile, expected: expected));

  Future<ThemeProfileRef> duplicate(ThemeProfileRef ref, {String? name}) =>
      _serial(() async {
        final source = (await _loadRecord(ref)).profile;
        return _save(source.copyWith(name: name));
      });

  /// Check a library action's optimistic revision before clearing any
  /// workspace selection. Archive itself still checks CAS again at commit.
  Future<void> checkCurrentRevision(ThemeProfileRef expected) =>
      _serial(() async {
        _current(await _readWritableIndex(), expected);
      });

  /// Archiving hides the profile from the library; it never deletes an asset
  /// or revision. Dormant workspaces and snapshots can keep using that ref.
  Future<void> archive(ThemeProfileRef expected) => _serial(() async {
    final index = await _readWritableIndex();
    final row = _current(index, expected);
    final rows = Map<String, _IndexRow>.of(index.rows)
      ..[expected.profileId] = row.archivedCopy();
    await _commitIndex(index, rows, const {});
  });

  _IndexRow _current(_Index index, ThemeProfileRef expected) {
    final row = index.rows[expected.profileId];
    if (row == null || row.archived || row.latest != expected) {
      throw const ThemeStorageException(ThemeStorageFailure.staleRevision);
    }
    return row;
  }

  Future<ThemeProfileRef> _save(
    ThemeProfile draft, {
    ThemeProfileRef? expected,
  }) async {
    final bytes = canonicalThemeJson(draft.toJson());
    if (bytes.length > _portableLimit(draft.wireSchemaVersion)) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
    }
    final profile = await _validated(bytes, loading: false);
    if (profile != draft) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
    }
    final index = await _readWritableIndex();
    final previous = expected == null ? null : _current(index, expected);
    if (previous == null && index.rows.length >= maxProfiles) {
      throw const ThemeStorageException(ThemeStorageFailure.quotaExceeded);
    }

    final mutable = profile.toJson();
    final variants = (mutable['variants'] as Map).cast<String, Object?>();
    final assets = <String, Uint8List>{};
    for (final variantData in variants.values) {
      final variant = (variantData as Map).cast<String, Object?>();
      if (!variant.containsKey('background')) continue;
      final bg = (variant['background'] as Map).cast<String, Object?>();
      final digest = bg['sha256'] as String;
      final image = base64Decode(bg.remove('data') as String);
      if (image.length != bg['bytes'] || themeDigest(image) != digest) {
        throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
      }
      assets[digest] = image;
    }
    final sounds = <String, Uint8List>{};
    if (profile.wireSchemaVersion == ThemeProfile.feedbackSchemaVersion) {
      final clips = ((mutable['feedback'] as Map)['clips'] as Map)
          .cast<String, Object?>();
      for (final entry in clips.entries) {
        final descriptor = (entry.value as Map).cast<String, Object?>();
        final wav = base64Decode(descriptor.remove('data') as String);
        if (wav.length != descriptor['bytes'] ||
            themeDigest(wav) != entry.key ||
            CanonicalWav.validate(wav) != descriptor['sampleCount']) {
          throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
        }
        sounds[entry.key] = wav;
      }
    }
    final manifest = canonicalThemeJson(mutable);
    final manifestLimit = _manifestLimit(profile.wireSchemaVersion);
    if (manifest.length > manifestLimit) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
    }
    var id = expected?.profileId ?? themeRandomId();
    while (expected == null && index.rows.containsKey(id)) {
      id = themeRandomId();
    }
    final ref = ThemeProfileRef(id, themeDigest(manifest));
    if (expected == ref) return ref;
    final revisions = {...?previous?.revisions, ref.revisionSha256};
    if (index.revisionCount -
            (previous?.revisions.length ?? 0) +
            revisions.length >
        maxRevisions) {
      throw const ThemeStorageException(ThemeStorageFailure.quotaExceeded);
    }

    final stage = <File, Uint8List>{};
    for (final pair in assets.entries) {
      final file = _blob(pair.key);
      if (!await _existingMatches(file, pair.value, ThemeBackground.maxBytes)) {
        stage[file] = pair.value;
      }
    }
    for (final pair in sounds.entries) {
      final file = _soundBlob(pair.key);
      if (!await _existingMatches(
        file,
        pair.value,
        ThemeFeedbackClip.maxBytes,
      )) {
        stage[file] = pair.value;
      }
    }
    final file = _manifest(ref);
    if (!await _existingMatches(file, manifest, manifestLimit)) {
      stage[file] = manifest;
    }
    final rows = Map<String, _IndexRow>.of(index.rows)
      ..[id] = _IndexRow(ref, profile.name, false, revisions);
    await _commitIndex(index, rows, stage);
    return ref;
  }

  Future<bool> _existingMatches(File file, Uint8List bytes, int max) async {
    final existing = await readThemeFile(file, max);
    if (existing == null) return false;
    if (!sameThemeBytes(existing, bytes)) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    return true;
  }

  Future<ThemeProfileRecord> _loadRecord(ThemeProfileRef ref) async {
    final index = await _readIndex();
    if (!(index.rows[ref.profileId]?.revisions.contains(ref.revisionSha256) ??
        false)) {
      throw const ThemeStorageException(ThemeStorageFailure.missingRevision);
    }
    final bytes = await readThemeFile(
      _manifest(ref),
      _maxFeedbackRevisionBytes,
    );
    if (bytes == null || themeDigest(bytes) != ref.revisionSha256) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    try {
      final manifest = decodeStoredThemeJson(bytes);
      final schema = manifest['schemaVersion'];
      if (schema is! int || bytes.length > _manifestLimit(schema)) {
        throw const FormatException('manifest');
      }
      final variants = (manifest['variants'] as Map).cast<String, Object?>();
      if (variants.length < 2 || variants.length > 3) {
        throw const FormatException('variants');
      }
      var total = 0;
      for (final entry in variants.entries) {
        final variant = (entry.value as Map).cast<String, Object?>();
        if (!variant.containsKey('background')) continue;
        if (entry.key != 'light' && entry.key != 'dark') {
          throw const FormatException('background mode');
        }
        final bg = (variant['background'] as Map).cast<String, Object?>();
        final size = bg['bytes'];
        final digest = bg['sha256'];
        if (bg.containsKey('data') ||
            size is! int ||
            size < 1 ||
            size > ThemeBackground.maxBytes ||
            digest is! String ||
            !validHex(digest, 64)) {
          throw const FormatException('background descriptor');
        }
        total += size;
        if (total > ThemeProfile.maxTotalMediaBytes) {
          throw const FormatException('media total');
        }
        final image = await readThemeFile(_blob(digest), size);
        if (image == null ||
            image.length != size ||
            themeDigest(image) != digest) {
          throw const FormatException('media digest');
        }
        bg['data'] = base64Encode(image);
      }
      if (schema == ThemeProfile.feedbackSchemaVersion) {
        final clips = ((manifest['feedback'] as Map)['clips'] as Map)
            .cast<String, Object?>();
        if (clips.length > ThemeFeedback.maxClips) {
          throw const FormatException('clips');
        }
        var audioTotal = 0;
        for (final entry in clips.entries) {
          final descriptor = (entry.value as Map).cast<String, Object?>();
          final size = descriptor['bytes'];
          if (!validHex(entry.key, 64) ||
              descriptor['sha256'] != entry.key ||
              descriptor.containsKey('data') ||
              size is! int ||
              size < 1 ||
              size > ThemeFeedbackClip.maxBytes) {
            throw const FormatException('clip descriptor');
          }
          audioTotal += size;
          if (audioTotal > ThemeFeedback.maxTotalClipBytes) {
            throw const FormatException('audio total');
          }
          final wav = await readThemeFile(_soundBlob(entry.key), size);
          if (wav == null ||
              wav.length != size ||
              themeDigest(wav) != entry.key ||
              CanonicalWav.validate(wav) != descriptor['sampleCount']) {
            throw const FormatException('clip digest');
          }
          descriptor['data'] = base64Encode(wav);
        }
      }
      final portable = canonicalThemeJson(manifest);
      final profile = await _validated(portable, loading: true);
      if (!sameThemeBytes(canonicalThemeJson(profile.toJson()), portable)) {
        throw const FormatException('profile changed');
      }
      return ThemeProfileRecord(ref, profile);
    } catch (_) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
  }

  Future<ThemeProfile> _validated(
    Uint8List bytes, {
    required bool loading,
  }) async {
    try {
      if (bytes.length > ThemeProfile.maxFeedbackManifestBytes) {
        throw const FormatException('bounded package');
      }
      final profile = await _validator(bytes);
      if (bytes.length > _portableLimit(profile.wireSchemaVersion)) {
        throw const FormatException('bounded schema');
      }
      return profile;
    } catch (_) {
      throw ThemeStorageException(
        loading
            ? ThemeStorageFailure.corruptStore
            : ThemeStorageFailure.invalidProfile,
      );
    }
  }

  Future<_Index> _readWritableIndex() async {
    final index = await _readIndex();
    if (index.recovered) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    return index;
  }

  Future<void> _checkDirectories() async {
    for (final path in [
      _root.path,
      '${_root.path}/blobs',
      '${_root.path}/revisions',
    ]) {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.directory &&
          type != FileSystemEntityType.notFound) {
        throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
      }
    }
  }

  Future<_Index> _readIndex() async {
    await _checkDirectories();
    try {
      final primary = await readThemeFile(_index, _maxIndexBytes);
      if (primary != null) return _Index.parse(primary, recovered: false);
      final backup = await readThemeFile(_backup, _maxIndexBytes);
      if (backup != null) return _Index.parse(backup, recovered: true);
      return _Index.empty();
    } on ThemeStorageException {
      final backup = await readThemeFile(_backup, _maxIndexBytes);
      if (backup != null) return _Index.parse(backup, recovered: true);
      rethrow;
    }
  }

  Future<void> _commitIndex(
    _Index previous,
    Map<String, _IndexRow> rows,
    Map<File, Uint8List> stage,
  ) async {
    final next = canonicalThemeJson({
      'schemaVersion': 1,
      'profiles': {
        for (final item in rows.entries) item.key: item.value.toJson(),
      },
    });
    final extra = [
      next.length,
      previous.bytes?.length ?? 0,
      for (final value in stage.values) value.length,
    ].fold<int>(0, (a, b) => a + b);
    if (next.length > _maxIndexBytes ||
        await _occupiedBytes() + extra > maxLibraryBytes) {
      throw const ThemeStorageException(ThemeStorageFailure.quotaExceeded);
    }
    // Blobs and manifests are immutable; publishing one before the index is
    // safe. An interrupted orphan is never loadable until its index commit.
    for (final entry in stage.entries) {
      await _writer.write(entry.key, entry.value);
    }
    if (previous.bytes != null) await _writer.write(_backup, previous.bytes!);
    await _writer.write(_index, next);
  }

  Future<int> _occupiedBytes() async {
    final type = await FileSystemEntity.type(_root.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return 0;
    if (type != FileSystemEntityType.directory) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    var size = 0;
    var count = 0;
    await for (final file in _root.list(recursive: true, followLinks: false)) {
      if (++count > maxRevisions * 4 + 32) {
        throw const ThemeStorageException(ThemeStorageFailure.quotaExceeded);
      }
      if (file is Link) {
        throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
      }
      if (file is File) size += await file.length();
      if (size > maxLibraryBytes) {
        throw const ThemeStorageException(ThemeStorageFailure.quotaExceeded);
      }
    }
    return size;
  }
}

final class _Index {
  const _Index(this.rows, this.bytes, this.recovered);
  factory _Index.empty() => const _Index({}, null, false);

  final Map<String, _IndexRow> rows;
  final Uint8List? bytes;
  final bool recovered;
  int get revisionCount =>
      rows.values.fold(0, (count, row) => count + row.revisions.length);

  factory _Index.parse(Uint8List bytes, {required bool recovered}) {
    try {
      final data = decodeStoredThemeJson(bytes);
      if (data.length != 2 ||
          data['schemaVersion'] is! int ||
          data['schemaVersion'] != 1 ||
          data['profiles'] is! Map) {
        throw const FormatException('index');
      }
      final source = (data['profiles'] as Map).cast<String, Object?>();
      if (source.length > ThemeProfileRepository.maxProfiles) {
        throw const FormatException('profiles');
      }
      final rows = <String, _IndexRow>{};
      var count = 0;
      for (final entry in source.entries) {
        final row = _IndexRow.parse(entry.key, entry.value);
        count += row.revisions.length;
        if (count > ThemeProfileRepository.maxRevisions) {
          throw const FormatException('revisions');
        }
        rows[entry.key] = row;
      }
      return _Index(rows, bytes, recovered);
    } catch (_) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
  }
}

final class _IndexRow {
  _IndexRow(this.latest, this.name, this.archived, Set<String> revisions)
    : revisions = Set.unmodifiable(revisions);
  final ThemeProfileRef latest;
  final String name;
  final bool archived;
  final Set<String> revisions;

  factory _IndexRow.parse(String id, Object? raw) {
    final data = (raw as Map).cast<String, Object?>();
    if (data.length != 4 ||
        data['name'] is! String ||
        data['archived'] is! bool ||
        data['latest'] is! String ||
        data['revisions'] is! List) {
      throw const FormatException('index row');
    }
    final name = data['name'] as String;
    if (name != name.trim() ||
        name.isEmpty ||
        name.runes.length > 64 ||
        RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true).hasMatch(name) ||
        const [
          ':/',
          'www.',
          '/',
          '\\',
          '<',
          '>',
          '@',
        ].any(name.toLowerCase().contains)) {
      throw const FormatException('index name');
    }
    final latest = ThemeProfileRef(id, data['latest'] as String);
    final rawRevisions = data['revisions'] as List;
    if (rawRevisions.length > ThemeProfileRepository.maxRevisions ||
        rawRevisions.any((v) => v is! String || !validHex(v, 64))) {
      throw const FormatException('index refs');
    }
    final revisions = rawRevisions.cast<String>().toSet();
    if (revisions.length != rawRevisions.length ||
        !revisions.contains(latest.revisionSha256)) {
      throw const FormatException('index refs');
    }
    return _IndexRow(latest, name, data['archived'] as bool, revisions);
  }

  _IndexRow archivedCopy() => _IndexRow(latest, name, true, revisions);

  Map<String, Object?> toJson() => {
    'latest': latest.revisionSha256,
    'name': name,
    'archived': archived,
    'revisions': revisions.toList()..sort(),
  };
}
