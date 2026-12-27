import 'dart:math';
import 'dart:typed_data';

import '../../models/theme_profile.dart';
import 'portable_theme_codec.dart';
import 'theme_photo_header.dart' show ThemePhotoHeader;
import 'theme_local_sound_codec.dart' show ThemeLocalSoundCodec;

/// Native transport chooses the same fixed caps; a caller can't request an
/// arbitrary size or path. Local gallery bytes need separate normalization;
/// the smaller portable PNG limit remains independent.
enum ThemePickKind {
  profile(ThemeProfile.maxFeedbackManifestBytes),
  background(ThemePhotoHeader.maxSourceBytes),
  sound(ThemeLocalSoundCodec.maxSourceBytes);

  const ThemePickKind(this.limit);
  final int limit;
}

enum ThemeExportTarget { saveFile, downloads, share }

sealed class ThemePickOutcome {
  const ThemePickOutcome();
}

final class ThemePicked extends ThemePickOutcome {
  ThemePicked(Uint8List value)
    : bytes = Uint8List.fromList(value).asUnmodifiableView();
  final Uint8List bytes;
}

final class ThemePickCancelled extends ThemePickOutcome {
  const ThemePickCancelled();
}

final class ThemePickUnavailable extends ThemePickOutcome {
  const ThemePickUnavailable();
}

final class ThemePickTooLarge extends ThemePickOutcome {
  const ThemePickTooLarge();
}

final class ThemePickFailed extends ThemePickOutcome {
  const ThemePickFailed({this.busy = false});
  final bool busy;
}

sealed class ThemeExportOutcome {
  const ThemeExportOutcome();
}

/// The named system destination reported success. Some providers don't report
/// their actual display name; never invent one or expose a URI.
final class ThemeExportSaved extends ThemeExportOutcome {
  const ThemeExportSaved({required this.bytes, this.name});
  final int bytes;
  final String? name;
}

/// System share sheet reports that the user selected an action; not proof
/// that a recipient received or retained the file.
final class ThemeExportShared extends ThemeExportOutcome {
  const ThemeExportShared(this.bytes);
  final int bytes;
}

final class ThemeExportUnconfirmed extends ThemeExportOutcome {
  const ThemeExportUnconfirmed(this.bytes);
  final int bytes;
}

final class ThemeExportCancelled extends ThemeExportOutcome {
  const ThemeExportCancelled();
}

final class ThemeExportUnavailable extends ThemeExportOutcome {
  const ThemeExportUnavailable();
}

final class ThemeExportFailed extends ThemeExportOutcome {
  const ThemeExportFailed();
}

final class ThemeExportInvalid extends ThemeExportOutcome {
  const ThemeExportInvalid(this.code);
  final ThemeFormatCode code;
}

typedef ThemeNativeRead = Future<Object?> Function(ThemePickKind kind);
typedef ThemeNativeWrite =
    Future<ThemeExportOutcome> Function(
      ThemeExportTarget target,
      String fileName,
      Uint8List bytes,
    );

/// Pure trust/delivery boundary, with the platform transport injected. Tests
/// can prove no writer/picker fallback or unvalidated bytes leave the codec
/// without starting Android or share UI. No settings/network work is done.
final class ThemeFileBoundary {
  const ThemeFileBoundary({required this.read, required this.write});
  final ThemeNativeRead read;
  final ThemeNativeWrite write;

  Future<ThemePickOutcome> pick({
    ThemePickKind kind = ThemePickKind.profile,
  }) async {
    try {
      final raw = await read(kind);
      if (raw is! Map) return const ThemePickFailed();
      switch (raw['status']) {
        case 'picked':
          final bytes = raw['bytes'];
          if (bytes is! Uint8List || bytes.isEmpty) {
            return const ThemePickFailed();
          }
          if (bytes.length > kind.limit) return const ThemePickTooLarge();
          return ThemePicked(bytes);
        case 'cancelled':
          return const ThemePickCancelled();
        case 'unavailable':
          return const ThemePickUnavailable();
        case 'tooLarge':
          return const ThemePickTooLarge();
        case 'busy':
          return const ThemePickFailed(busy: true);
        default:
          return const ThemePickFailed();
      }
    } catch (_) {
      // Do not copy a provider's exception, name, path or raw file into UI.
      return const ThemePickFailed();
    }
  }

  Future<ThemeExportOutcome> export(
    ThemeProfile profile,
    ThemeExportTarget target,
  ) async {
    final Uint8List bytes;
    try {
      // Validate again before invoking any platform writer or chooser.
      bytes = await PortableThemeCodec.encode(profile);
    } on ThemeFormatException catch (error) {
      return ThemeExportInvalid(error.code);
    } catch (_) {
      return const ThemeExportFailed();
    }
    try {
      final random = Random.secure();
      final suffix = List.generate(
        6,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      // Never derive the filesystem name from a profile's user-chosen title.
      return await write(target, 'monetbox-theme-$suffix.monettheme', bytes);
    } catch (_) {
      return const ThemeExportFailed();
    }
  }
}
