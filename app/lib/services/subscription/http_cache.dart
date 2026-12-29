import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Кэш последнего HTTP-ответа подписки (body + headers). Используется
/// `SubscriptionDetailScreen → Source` чтобы показать реальный запрос,
/// а не реконструкцию из `SubscriptionMeta`.
///
/// Файлы:
///   app_support/sub_cache/`<hash>`          — сырое тело (как пришло по HTTP)
///   app_support/sub_cache/`<hash>`.headers  — JSON `{header: value, ...}`
///
/// §603 — `<hash>` = sha256(url) в hex. Прежний ключ `url.hashCode` (32 бита)
/// давал коллизии и не обещан стабильным между версиями Dart; файлы под ним
/// переименовываются в новый ключ при первом обращении ([_migrateLegacy]).
class HttpCache {
  HttpCache._();

  @visibleForTesting
  static String keyFor(String url) =>
      sha256.convert(utf8.encode(url)).toString();

  /// Ключ до §603. Только для переноса старых файлов.
  @visibleForTesting
  static String legacyKeyFor(String url) => url.hashCode.toRadixString(16);

  static String _hash(String url) => keyFor(url);

  /// §603 — одноразовый перенос файлов старого ключа под новый. Переносим, а
  /// не прогреваем заново: у файловой подписки снапшот — единственная копия
  /// данных. Новый файл уже есть → старый не нужен, удаляем. Best-effort.
  static void _migrateLegacy(
      Directory dir, String url, bool Function()? stillCurrent) {
    final legacy = legacyKeyFor(url);
    final key = keyFor(url);
    for (final suffix in const ['', '.headers']) {
      if (stillCurrent?.call() == false) return;
      try {
        final old = File('${dir.path}/$legacy$suffix');
        if (!old.existsSync()) continue;
        final target = File('${dir.path}/$key$suffix');
        // The ownership check and mutation stay in the same isolate turn.
        if (target.existsSync()) {
          old.deleteSync();
        } else {
          old.renameSync(target.path);
        }
      } catch (_) {
        // best-effort: кэш опционален
      }
    }
  }

  static Future<Directory> _dir({bool Function()? stillCurrent}) async {
    final root = await getApplicationSupportDirectory();
    final d = Directory('${root.path}/sub_cache');
    if (stillCurrent?.call() != false && !d.existsSync()) {
      d.createSync(recursive: true);
    }
    return d;
  }

  // Local provenance only; these files travel with the workspace cache.
  static File _defaultMarker(Directory dir, String url) =>
      File('${dir.path}/${_hash(url)}.default-profile-v2');
  static File _pendingIsolation(Directory dir, String url) =>
      File('${dir.path}/${_hash(url)}.legacy-isolation-pending');

  /// A raw URL cache from older versions may contain a Custom response. Move
  /// ambiguous bytes aside without assigning them to a profile or deleting
  /// them. A completed marker avoids re-quarantining newly verified defaults.
  /// The pending marker prevents reads after an interrupted migration.
  static Future<bool> isolateAmbiguousLegacyDefault(String url,
      {bool Function()? stillCurrent}) async {
    try {
      final dir = await _dir(stillCurrent: stillCurrent);
      if (stillCurrent?.call() == false) return false;
      final verified = _defaultMarker(dir, url);
      final pending = _pendingIsolation(dir, url);
      if (verified.existsSync()) {
        if (pending.existsSync()) pending.deleteSync();
        return true;
      }
      pending.writeAsStringSync('pending', flush: true);
      // Both cache hash schemes may be present. Retain every original file.
      for (final key in {_hash(url), legacyKeyFor(url)}) {
        for (final suffix in const ['', '.headers']) {
          final original = File('${dir.path}/$key$suffix');
          if (!original.existsSync()) continue;
          var n = 0;
          File destination;
          do {
            destination = File('${dir.path}/legacy-ambiguous-$key$suffix.${n++}');
          } while (destination.existsSync());
          original.renameSync(destination.path);
        }
      }
      verified.writeAsStringSync('isolated', flush: true);
      pending.deleteSync();
      return true;
    } catch (_) {
      // Preserve the pending marker and any bytes already relocated. A later
      // refresh may retry the isolation but must never read the old body.
      return false;
    }
  }

  static Future<void> save(
    String url,
    String body,
    Map<String, String> headers, {
    bool Function()? stillCurrent,
    bool verifiedDefault = false,
    bool requireLegacyIsolation = false,
  }) async {
    final dir = await _dir(stillCurrent: stillCurrent);
    if (stillCurrent?.call() == false) return;
    if (requireLegacyIsolation || _pendingIsolation(dir, url).existsSync()) {
      if (!verifiedDefault ||
          !await isolateAmbiguousLegacyDefault(url, stillCurrent: stillCurrent)) {
        return;
      }
      if (stillCurrent?.call() == false) return;
    }
    final key = _hash(url);
    _migrateLegacy(dir, url, stillCurrent);
    if (stillCurrent?.call() == false) return;
    // §101 — атомарно (tmp → rename): save вызывается unawaited, kill
    // процесса mid-write не должен оставить обрезанное тело (rehydrate
    // распарсит его в 0 нод при «живом» lastNodeCount).
    final bodySaved = await _writeAtomic('${dir.path}/$key', body, stillCurrent);
    if (!bodySaved) return;
    final headersSaved = await _writeAtomic(
        '${dir.path}/$key.headers', jsonEncode(headers), stillCurrent);
    if (verifiedDefault && headersSaved) {
      await _writeAtomic(_defaultMarker(dir, url).path, 'verified', stillCurrent);
    }
  }

  /// Монотонный суффикс tmp-файлов: конкурентные save одного URL не должны
  /// красть tmp друг у друга (rename бросал бы PathNotFound в unawaited).
  static int _tmpSeq = 0;

  static Future<bool> _writeAtomic(String path, String content,
      bool Function()? stillCurrent) async {
    if (stillCurrent?.call() == false) return false;
    final tmp = File('$path.${_tmpSeq++}.tmp');
    try {
      // Директория могла исчезнуть между _dir() и записью (в тестах — очистка
      // temp между кейсами; на устройстве — clear cache). recursive:true
      // идемпотентен, не бросает если уже есть.
      await tmp.parent.create(recursive: true);
      await tmp.writeAsString(content, flush: true);
      if (stillCurrent?.call() == false) {
        await tmp.delete();
        return false;
      }
      // The ownership check and short atomic rename must not yield to another
      // source/scene edit between the two operations.
      tmp.renameSync(path);
      return true;
    } catch (_) {
      // Кэш опционален (save вызывается unawaited, §101). Провал записи не
      // должен ни ронять поток, ни всплывать как unhandled из unawaited-future.
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      return false;
    }
  }

  /// §615 — путь файла тела [url] в кэше (для лога, когда его нет).
  static Future<String> bodyPath(String url) async {
    try {
      final root = await getApplicationSupportDirectory();
      return '${root.path}/sub_cache/${_hash(url)}';
    } catch (_) {
      return 'sub_cache/${_hash(url)}';
    }
  }

  static Future<String?> loadBody(String url,
      {bool Function()? stillCurrent}) async {
    try {
      final dir = await _dir(stillCurrent: stillCurrent);
      if (stillCurrent?.call() == false ||
          _pendingIsolation(dir, url).existsSync()) {
        return null;
      }
      _migrateLegacy(dir, url, stillCurrent);
      final f = File('${dir.path}/${_hash(url)}');
      if (!f.existsSync()) return null;
      // await обязателен: без него ошибка чтения пролетит мимо catch ниже
      // и вместо null прилетит исключение вызывающему (lint
      // unawaited_return_in_try_block, Flutter 3.47).
      final body = await f.readAsString();
      return stillCurrent?.call() == false ? null : body;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, String>?> loadHeaders(String url,
      {bool Function()? stillCurrent}) async {
    try {
      final dir = await _dir(stillCurrent: stillCurrent);
      if (stillCurrent?.call() == false ||
          _pendingIsolation(dir, url).existsSync()) {
        return null;
      }
      _migrateLegacy(dir, url, stillCurrent);
      final f = File('${dir.path}/${_hash(url)}.headers');
      if (!f.existsSync()) return null;
      final raw = await f.readAsString();
      if (stillCurrent?.call() == false) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// §603 — скопировать кэш [from] под [to] (смена адреса подписки без
  /// фетча: прежние узлы живут до первого успешного обновления по новому
  /// адресу). Кэша [from] нет или у [to] уже свой — ничего не делаем.
  static Future<void> copy(String from, String to,
      {bool Function()? stillCurrent}) async {
    if (from == to || stillCurrent?.call() == false) return;
    if (await loadBody(to, stillCurrent: stillCurrent) != null ||
        stillCurrent?.call() == false) {
      return;
    }
    final body = await loadBody(from, stillCurrent: stillCurrent);
    if (body == null || stillCurrent?.call() == false) return;
    final headers = await loadHeaders(from, stillCurrent: stillCurrent);
    if (stillCurrent?.call() == false) return;
    await save(to, body, headers ?? const {}, stillCurrent: stillCurrent);
  }

  /// §129 — удалить кэш (тело + headers) осиротевшего ключа. Используется при
  /// смене источника подписки: старый url больше не адресуется, его снапшот
  /// не нужен. Best-effort: отсутствие файлов — не ошибка.
  static Future<void> remove(String url, {bool Function()? stillCurrent}) async {
    try {
      final dir = await _dir(stillCurrent: stillCurrent);
      if (stillCurrent?.call() == false ||
          _pendingIsolation(dir, url).existsSync()) {
        return;
      }
      _migrateLegacy(dir, url, stillCurrent);
      final key = _hash(url);
      for (final suffix in const ['', '.headers']) {
        if (stillCurrent?.call() == false) return;
        final file = File('${dir.path}/$key$suffix');
        if (file.existsSync()) file.deleteSync();
      }
    } catch (_) {
      // best-effort
    }
  }
}
