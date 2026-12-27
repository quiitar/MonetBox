import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum ThemeStorageFailure {
  invalidReference,
  invalidProfile,
  missingRevision,
  staleRevision,
  corruptStore,
  quotaExceeded,
  writeFailed,
  commitUncertain,
  staleWorkspace,
  selectionChanged,
}

/// A sanitized local storage error. No name, path, bytes or raw exception
/// should escape to a notification, debug log or translated UI error.
final class ThemeStorageException implements Exception {
  const ThemeStorageException(this.failure);
  final ThemeStorageFailure failure;

  @override
  String toString() => 'ThemeStorageException(${failure.name})';
}

final class ThemeProfileRef {
  factory ThemeProfileRef(String profileId, String revisionSha256) {
    if (!validHex(profileId, 32) || !validHex(revisionSha256, 64)) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidReference);
    }
    return ThemeProfileRef._(profileId, revisionSha256);
  }

  const ThemeProfileRef._(this.profileId, this.revisionSha256);
  final String profileId;
  final String revisionSha256;

  factory ThemeProfileRef.fromJson(Map<String, Object?> json) {
    if (json.length != 2 ||
        json['profileId'] is! String ||
        json['revisionSha256'] is! String) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidReference);
    }
    return ThemeProfileRef(
      json['profileId'] as String,
      json['revisionSha256'] as String,
    );
  }

  Map<String, Object?> toJson() => {
    'profileId': profileId,
    'revisionSha256': revisionSha256,
  };

  @override
  bool operator ==(Object other) =>
      other is ThemeProfileRef &&
      profileId == other.profileId &&
      revisionSha256 == other.revisionSha256;
  @override
  int get hashCode => Object.hash(profileId, revisionSha256);
}

bool validHex(String value, int length) =>
    value.length == length &&
    value.codeUnits.every((c) => (c >= 48 && c <= 57) || (c >= 97 && c <= 102));

String themeRandomId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String themeDigest(Uint8List bytes) => sha256.convert(bytes).toString();

Uint8List canonicalThemeJson(Object? object) {
  Object? sorted(Object? value) {
    if (value is Map<String, Object?>) {
      final keys = value.keys.toList()..sort();
      return {for (final key in keys) key: sorted(value[key])};
    }
    if (value is List) return value.map(sorted).toList();
    return value;
  }

  return Uint8List.fromList(utf8.encode('${jsonEncode(sorted(object))}\n'));
}

bool sameThemeBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Internal documents are always written in our canonical form. Exact
/// re-encoding rejects duplicate keys, noncanonical numbers and any
/// otherwise silently discarded input. Portable packages use their own
/// independent strict lexical codec.
Map<String, Object?> decodeStoredThemeJson(Uint8List bytes) {
  try {
    final raw = jsonDecode(utf8.decode(bytes));
    if (raw is! Map<String, Object?> ||
        !sameThemeBytes(canonicalThemeJson(raw), bytes)) {
      throw const FormatException('noncanonical document');
    }
    return raw;
  } catch (_) {
    throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
  }
}

/// Reject links and oversized files without trusting metadata as the bound.
/// Read at most limit+1 even if size changes between stat and open.
Future<Uint8List?> readThemeFile(File file, int limit) async {
  RandomAccessFile? handle;
  try {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file || await file.length() > limit) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    handle = await file.open();
    final bytes = await handle.read(limit + 1);
    if (bytes.length > limit) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    return bytes;
  } on ThemeStorageException {
    rethrow;
  } catch (_) {
    throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
  } finally {
    await handle?.close();
  }
}

/// Bounded caller-supplied bytes, flushed staging file, same-directory rename.
/// [beforeCommit] runs synchronously immediately before the rename; scene
/// selection supplies its generation guard here. No post-commit rollback:
/// if readback cannot verify committed bytes report uncertainty explicitly.
class ThemeAtomicFileWriter {
  const ThemeAtomicFileWriter();

  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) async {
    File? staged;
    var committed = false;
    try {
      await file.parent.create(recursive: true);
      staged = File('${file.path}.tmp-${themeRandomId()}');
      await staged.create(exclusive: true);
      await staged.writeAsBytes(bytes, flush: true);
      final actual = await readThemeFile(staged, bytes.length);
      if (actual == null || !sameThemeBytes(actual, bytes)) {
        throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
      }
      beforeCommit?.call();
      staged.renameSync(file.path);
      committed = true;
      staged = null;
      final readback = await readThemeFile(file, bytes.length);
      if (readback == null || !sameThemeBytes(readback, bytes)) {
        throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
      }
    } on ThemeStorageException {
      if (committed) {
        throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
      }
      rethrow;
    } catch (_) {
      throw ThemeStorageException(
        committed
            ? ThemeStorageFailure.commitUncertain
            : ThemeStorageFailure.writeFailed,
      );
    } finally {
      try {
        if (await staged?.exists() ?? false) await staged!.delete();
      } catch (_) {
        // A staging orphan is never an active or indexed record.
      }
    }
  }
}
