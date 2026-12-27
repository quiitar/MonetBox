import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/theme_profile.dart';
import '../url_launcher.dart';
import '../../vpn/platform_channels.dart';
import 'theme_file_boundary.dart';

export 'theme_file_boundary.dart'
    show
        ThemePickKind,
        ThemePickOutcome,
        ThemePicked,
        ThemePickCancelled,
        ThemePickUnavailable,
        ThemePickTooLarge,
        ThemePickFailed,
        ThemeExportTarget,
        ThemeExportOutcome,
        ThemeExportSaved,
        ThemeExportShared,
        ThemeExportUnconfirmed,
        ThemeExportCancelled,
        ThemeExportUnavailable,
        ThemeExportFailed,
        ThemeExportInvalid;

/// Explicit user-triggered local theme document actions. The input path is
/// intentionally NOT `file_picker.pickFiles` or the legacy native reader:
/// Android's generic picker first caches an unbounded provider stream. Our
/// dedicated native path stops at the fixed cap + one byte before any Dart
/// decode. There is no implicit network, clipboard, import or apply fallback.
abstract final class ThemeFileIO {
  static const _channel = MethodChannel(PlatformChannels.utils);
  static const _boundary = ThemeFileBoundary(
    read: _pickNative,
    write: _writeNative,
  );

  // A single user-triggered device operation across native import, SAF save,
  // MediaStore and share. A second tap must not replace the first chooser.
  static bool _active = false;

  static Future<ThemePickOutcome> pick() => _pick(ThemePickKind.profile);
  static Future<ThemePickOutcome> pickBackground() =>
      _pick(ThemePickKind.background);
  static Future<ThemePickOutcome> pickSound() => _pick(ThemePickKind.sound);

  static Future<ThemePickOutcome> _pick(ThemePickKind kind) async {
    if (_active) return const ThemePickFailed(busy: true);
    _active = true;
    try {
      return await _boundary.pick(kind: kind);
    } finally {
      _active = false;
    }
  }

  static Future<ThemeExportOutcome> export(
    ThemeProfile profile,
    ThemeExportTarget target,
  ) async {
    if (_active) return const ThemeExportFailed();
    _active = true;
    try {
      return await _boundary.export(profile, target);
    } finally {
      _active = false;
    }
  }

  static Future<Object?> _pickNative(ThemePickKind kind) async {
    try {
      return await _channel.invokeMethod<Object?>('pickThemeDocument', {
        'kind': kind.name,
      });
    } on MissingPluginException {
      return const {'status': 'unavailable'};
    } on PlatformException {
      return const {'status': 'failed'};
    }
  }

  static Future<ThemeExportOutcome> _writeNative(
    ThemeExportTarget target,
    String fileName,
    Uint8List bytes,
  ) async {
    try {
      switch (target) {
        case ThemeExportTarget.saveFile:
          // Reuse the existing Android Save As chooser only for bounded
          // *output*. No untrusted provider bytes are fetched by this plugin.
          if (!await UrlLauncher.hasRealFilePicker()) {
            return const ThemeExportUnavailable();
          }
          final uri = await FilePicker.saveFile(
            fileName: fileName,
            bytes: bytes,
          );
          return uri == null
              ? const ThemeExportCancelled()
              : ThemeExportSaved(bytes: bytes.length);
        case ThemeExportTarget.downloads:
          // Dedicated transaction: native MediaStore pending row, exact bytes,
          // cleanup on write failure; legacy backup export is untouched.
          final result = await _channel.invokeMethod<Object?>(
            'saveThemeDocumentToDownloads',
            {'fileName': fileName, 'bytes': bytes},
          );
          if (result is! Map) return const ThemeExportFailed();
          switch (result['status']) {
            case 'saved':
              final name = result['name'];
              final safeName =
                  name is String &&
                      RegExp(
                        r'^monetbox-theme-[0-9a-f]{12}( \([0-9]{1,6}\))?\.monettheme$',
                      ).hasMatch(name)
                  ? name
                  : null;
              return ThemeExportSaved(bytes: bytes.length, name: safeName);
            case 'unavailable':
              return const ThemeExportUnavailable();
            case 'cancelled':
              return const ThemeExportCancelled();
            default:
              return const ThemeExportFailed();
          }
        case ThemeExportTarget.share:
          // System share sheet only, with a generated safe name. An explicit
          // user action chooses the recipient/app; no hidden upload or URL.
          final result = await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(
                  bytes,
                  name: fileName,
                  mimeType: 'application/json',
                ),
              ],
              fileNameOverrides: [fileName],
              subject: 'MonetBox theme',
            ),
          );
          return switch (result.status) {
            ShareResultStatus.success => ThemeExportShared(bytes.length),
            ShareResultStatus.dismissed => const ThemeExportCancelled(),
            ShareResultStatus.unavailable => ThemeExportUnconfirmed(
              bytes.length,
            ),
          };
      }
    } on MissingPluginException {
      return const ThemeExportUnavailable();
    } on PlatformException catch (error) {
      // Only the known no-picker code is read; never disclose raw message or
      // plugin-selected URI/path/recipient. No fallback to another target.
      return error.code == 'explorer_not_found'
          ? const ThemeExportUnavailable()
          : const ThemeExportFailed();
    } catch (_) {
      return const ThemeExportFailed();
    }
  }
}
