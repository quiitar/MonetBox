import 'dart:typed_data';

import 'theme_storage.dart';

/// Live v3 feedback activation is device-local. The exact v1 pointer format
/// remains valid, including for appearance-only or restored v3 revisions.
final class ThemeSelectionPointer {
  const ThemeSelectionPointer(this.ref, [this.activation]);
  final ThemeProfileRef? ref;
  final String? activation;

  factory ThemeSelectionPointer.decode(Uint8List bytes) {
    final data = decodeStoredThemeJson(bytes);
    final version = data['schemaVersion'];
    final activation = data['activation'];
    if (version is! int ||
        !data.containsKey('active') ||
        (version == 1 && data.length != 2) ||
        (version == 2 &&
            (data.length != 3 ||
                activation is! String ||
                !validHex(activation, 32))) ||
        (version != 1 && version != 2)) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    final raw = data['active'];
    if (raw == null) {
      if (version != 1) {
        throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
      }
      return const ThemeSelectionPointer(null);
    }
    final ref = ThemeProfileRef.fromJson((raw as Map).cast<String, Object?>());
    return ThemeSelectionPointer(ref, activation as String?);
  }

  Uint8List encode() => canonicalThemeJson({
    'schemaVersion': activation == null ? 1 : 2,
    'active': ref?.toJson(),
    if (activation != null) 'activation': activation,
  });

  /// Preserve legacy and invalid pointers exactly. Only a strictly parsed
  /// activation is removed; no raw corruption can become a valid selection.
  static Uint8List withoutActivation(Uint8List bytes) {
    try {
      final pointer = ThemeSelectionPointer.decode(bytes);
      return pointer.activation == null
          ? bytes
          : ThemeSelectionPointer(pointer.ref).encode();
    } catch (_) {
      return bytes;
    }
  }
}
