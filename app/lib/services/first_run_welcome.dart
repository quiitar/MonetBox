import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';

/// Install/UI lifecycle, not scene or VPN state. Do not include this marker in
/// SettingsStorage, exported backups, workspace slots or snapshot restores.
abstract final class FirstRunWelcomeStore {
  static const markerKey = 'monetbox_first_launch_setup_v1';
  static const pending = 'pending';
  static const completed = 'completed';
  static const existing = 'existing';
  static bool _completedThisProcess = false;
  static bool get completedThisProcess => _completedThisProcess;

  @visibleForTesting
  static void resetForTesting() => _completedThisProcess = false;

  /// Probe once before ordinary bootstrap seeds the settings file. Existing
  /// files (including unreadable originals and recovery backups) count as
  /// evidence, not an opportunity to overwrite their data. Unknown = bypass.
  static Future<bool> prepare({required bool recoveredExisting}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final marker = prefs.getString(markerKey);
      if (recoveredExisting) {
        if (marker == null || marker == pending) {
          await prefs.setString(markerKey, existing);
        }
        return false;
      }
      // A killed first-run may already have the bootstrap-generated settings
      // or a subscription saved intentionally by this welcome.
      if (marker == pending) return true;
      if (marker != null) return false;
      final alreadyUsed =
          prefs.getKeys().any((key) => key != markerKey) ||
          await _hasExistingStorage();
      if (alreadyUsed) {
        await prefs.setString(markerKey, existing);
        return false;
      }
      // Persist before bootstrap writes any defaults; otherwise interruption
      // between initial data seeding and first frame would skip the welcome.
      return await prefs.setString(markerKey, pending);
    } catch (e) {
      AppLog.I.warning('First-run eligibility unavailable: ${e.runtimeType}');
      return false;
    }
  }

  static Future<bool> isPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(markerKey) == pending;
    } catch (_) {
      return false;
    }
  }

  /// Only explicit Finish or Skip calls this. A failed preference write must
  /// not silently masquerade as completion.
  static Future<void> complete() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      if (!await prefs.setString(markerKey, completed)) {
        throw StateError('First-run completion was not saved');
      }
    } catch (_) {
      // SharedPreferences can update its memory cache before the async
      // platform write. A failed completion remains retryable, not done.
      try {
        await prefs.setString(markerKey, pending);
      } catch (_) {}
      rethrow;
    }
    _completedThisProcess = true;
  }

  static Future<bool> _hasExistingStorage() async {
    final docs = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    for (final name in [
      'lxbox_settings.json',
      'lxbox_settings.json.bak',
      'lxbox_settings.json.v0.bak',
      'workspaces.json',
    ]) {
      if (await File('${docs.path}/$name').exists()) return true;
    }
    if (await Directory('${docs.path}/workspaces').exists()) return true;
    if (await File('${support.path}/singbox_config.json').exists()) return true;
    if (await Directory('${support.path}/sub_cache').exists()) return true;
    // Snapshot stores live outside auto-backup/scene storage. A user with
    // retained snapshots is not a blank install even if the scene is absent.
    if (await Directory(
      '${support.parent.path}/no_backup/snapshots',
    ).exists()) {
      return true;
    }
    return false;
  }
}
