import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../vpn/platform_channels.dart';
import 'app_log.dart';
import 'automation/event_emitter.dart';
import 'install_source.dart';
import 'ota/github_ota_release.dart';
import 'ota/github_ota_notes.dart';
import 'settings_storage.dart';
import 'subscription/user_agent.dart';

/// Lightweight GitHub Releases polling, once a day per channel. Stable
/// installs default to latest, RC builds default to the combined stable + prerelease list.
/// GitHub users can explicitly opt in to prereleases.
/// Surfaces new versions via [latest] notifier. UI subscribes and shows
/// a SnackBar or an update panel. Only a fresh, canonical fork release can
/// supply verified OTA APKs; store builds retain their store destinations.
///
/// Spec: docs/spec/tasks/036F-update-check/spec.md
class UpdateChecker {
  UpdateChecker._();
  static final UpdateChecker I = UpdateChecker._();

  static const _upstreamApi =
      'https://api.github.com/repos/Leadaxe/LxBox/releases/latest';

  /// Fallback — own manifest, committed to repo on every release by CI.
  /// Используется когда api.github.com даёт 403/429/5xx/timeout (типичный
  /// сценарий — shared VPN exit IP исчерпал anonymous 60 req/h cap).
  /// Schema контролируем сами; raw-endpoint cdn-cached, anti-abuse лояльнее.
  static const _upstreamManifest =
      'https://raw.githubusercontent.com/Leadaxe/LxBox/main/docs/latest.json';
  static const _forkCachePrefix = '$githubOtaRepository:';
  static const _betaCachePrefix = '$githubOtaRepository:beta:';
  static const _betaPreferenceKey = 'ota_receive_beta';
  static const _betaCheckKey = 'ota_beta_last_check_at';
  static const _betaCacheKey = 'ota_beta_last_known_version';
  static const _betaDismissKey = 'ota_beta_dismissed_version';
  static const _betaPageSize = 100;
  // Bound requests, but never declare success with an incomplete scan.
  static const _maxBetaPages = 20;
  static const _upstreamRelease =
      'https://github.com/Leadaxe/LxBox/releases/tag';
  static const _httpTimeout = Duration(seconds: 10);
  static const _minCheckInterval = Duration(hours: 24);

  /// Latest release info, populated after [maybeCheck] / [forceCheck] success.
  /// Null until first successful check; null after dismiss (per spec — banner
  /// hides only for the dismissed tag, not forever).
  final ValueNotifier<UpdateInfo?> latest = ValueNotifier<UpdateInfo?>(null);

  /// A downloadable offer is a capability scoped to the current workspace
  /// and channel, not merely a matching version string.
  bool isCurrentOffer(GitHubOtaRelease release) =>
      InstallSourceResolver.current == InstallSource.github &&
      _current(_channelGeneration) &&
      identical(latest.value?.ota, release);

  /// Notify other open Settings/About panels after a successful local switch.
  final ValueNotifier<int> channelChanges = ValueNotifier<int>(0);
  int _channelGeneration = 0;
  int _workspaceGeneration = SettingsStorage.nativePrefsGeneration.value;
  int? _activeCheckGeneration;
  bool _changingChannel = false;
  bool get _inFlight => _activeCheckGeneration == _channelGeneration;

  bool _current(int generation) =>
      !_changingChannel &&
      _channelGeneration == generation &&
      _workspaceGeneration == SettingsStorage.nativePrefsGeneration.value;

  /// Import/restore and workspace swaps remount Home. Invalidate both stale
  /// metadata and the previous workspace's in-flight network response first.
  void _syncWorkspace() {
    final generation = SettingsStorage.nativePrefsGeneration.value;
    if (_workspaceGeneration == generation) return;
    _workspaceGeneration = generation;
    _channelGeneration++;
    latest.value = null;
    channelChanges.value++;
  }

  /// Гидратирует [latest] из cached `last_known_version` (если он newer
  /// чем [localVersion] и не dismissed). Вызывается одноразово при старте,
  /// чтобы UI мгновенно показал известный апдейт без сетевого запроса.
  /// Dev builds (`X.Y.Z-dev.N`, `0.0.0-dev`) — это локальные сборки между
  /// тегами. Сравнивать их с release tag'ами бессмысленно: они всегда
  /// «younger» и UpdateChecker предложит «v1.8.3 available» сразу после
  /// `flutter run`. Skip для всех dev-версий — manual «Check now» из UI
  /// в любом случае работает.
  ///
  /// §605 — публичная и статическая: first-run вопрос об автопроверке
  /// (`home_dialogs.dart`) проверяет dev-сборку тем же правилом.
  static bool isDevBuild(String version) =>
      version.contains('-dev') ||
      (version.startsWith('0.0.0') && !isGitHubOtaBetaVersion(version));

  /// Build-derived default is retained until the user explicitly chooses.
  /// App-store installs never consult the GitHub prerelease feed.
  Future<bool> betaUpdatesEnabled({required String localVersion}) async {
    if (InstallSourceResolver.current != InstallSource.github) return false;
    final saved = await SettingsStorage.getVar(_betaPreferenceKey, '');
    return switch (saved) {
      'true' => true,
      'false' => false,
      _ => isGitHubOtaBetaVersion(localVersion),
    };
  }

  /// Changing channels invalidates the displayed release immediately. A
  /// response from a previous in-flight request cannot republish its APK.
  /// This operation reads local cache only; network requires a separate check.
  Future<void> setBetaUpdatesEnabled({
    required String localVersion,
    required bool enabled,
  }) async {
    if (InstallSourceResolver.current != InstallSource.github) return;
    _syncWorkspace();
    if (_changingChannel) throw StateError('update channel change in progress');
    _changingChannel = true;
    final workspace = _workspaceGeneration;
    final generation = ++_channelGeneration;
    latest.value = null;
    try {
      await SettingsStorage.saveBetaUpdatePreference(
        generation: workspace,
        enabled: enabled,
      );
      channelChanges.value++;
    } catch (error, stack) {
      _changingChannel = false;
      if (_current(generation)) {
        try {
          await hydrate(localVersion: localVersion);
        } catch (_) {
          // Preserve the original storage error for the UI.
        }
      }
      Error.throwWithStackTrace(error, stack);
    } finally {
      _changingChannel = false;
    }
    if (_current(generation)) await hydrate(localVersion: localVersion);
  }

  /// Local status and auto-throttle read the selected feed only.
  Future<DateTime?> lastCheckFor({required String localVersion}) async {
    if (!await betaUpdatesEnabled(localVersion: localVersion)) {
      return SettingsStorage.getLastUpdateCheck();
    }
    return DateTime.tryParse(await SettingsStorage.getVar(_betaCheckKey, ''));
  }

  /// A dismissed beta tag is independent from stable/store notifications.
  Future<bool> isDismissed(String tag) async {
    final beta =
        InstallSourceResolver.current == InstallSource.github &&
        isGitHubOtaBetaTag(tag);
    final dismissed = beta
        ? await SettingsStorage.getVar(_betaDismissKey, '')
        : await SettingsStorage.getDismissedUpdateVersion();
    return tag == dismissed;
  }

  Future<void> hydrate({required String localVersion}) async {
    _syncWorkspace();
    if (isDevBuild(localVersion) || _changingChannel || _inFlight) return;
    final generation = _channelGeneration;
    final fork = InstallSourceResolver.current == InstallSource.github;
    final beta = await betaUpdatesEnabled(localVersion: localVersion);
    if (!_current(generation)) return;
    // Do not surface a previously loaded feed when entering the combined track,
    // nor retain its RC metadata when hydrating the stable feed.
    if (beta || (fork && isGitHubOtaBetaTag(latest.value?.tag ?? ''))) {
      latest.value = null;
    }
    final cached = beta
        ? await SettingsStorage.getVar(_betaCacheKey, '')
        : await SettingsStorage.getLastKnownVersion();
    final prefix = beta ? _betaCachePrefix : _forkCachePrefix;
    final tag = fork
        ? (cached.startsWith(prefix) ? cached.substring(prefix.length) : '')
        : (cached.startsWith(_forkCachePrefix) ? '' : cached);
    if (tag.isEmpty) return;
    if (await isDismissed(tag)) return;
    if (!_newer(tag, localVersion, fork, beta) ||
        !_current(generation) ||
        _inFlight) {
      return;
    }
    latest.value = UpdateInfo(
      tag: tag,
      name: tag,
      htmlUrl: _releasePage(tag, fork),
      publishedAt: null,
    );
  }

  /// Проверка с учётом throttle / toggle. Тихо пропускает если:
  /// - dev-build (`-dev.N`, `0.0.0-dev`)
  /// - `auto_check_updates` выключен
  /// - последний успешный check был < 24h назад
  /// - сеть недоступна / GitHub вернул не-200
  Future<void> maybeCheck({required String localVersion}) async {
    _syncWorkspace();
    if (_inFlight || _changingChannel) return;
    if (isDevBuild(localVersion)) return;
    final generation = _channelGeneration;
    final enabled = await SettingsStorage.getAutoCheckUpdates();
    if (!enabled) return;
    final last = await lastCheckFor(localVersion: localVersion);
    if (last != null &&
        DateTime.now().toUtc().difference(last) < _minCheckInterval) {
      return;
    }
    if (!_current(generation)) return;
    await _check(localVersion: localVersion, source: 'auto');
  }

  /// Принудительная проверка — bypass cap и toggle. Вызывается из UI кнопки
  /// "Check now" (About / App Settings). Возвращает результат для caller'а
  /// (показать snackbar "you're up to date" / "checking..." и т.п.).
  /// На dev-build всё равно выполняется — юзер явно нажал кнопку.
  Future<UpdateCheckResult> forceCheck({required String localVersion}) async {
    _syncWorkspace();
    if (_inFlight || _changingChannel) {
      return UpdateCheckResult.skipped('check already in flight');
    }
    return _check(localVersion: localVersion, source: 'manual');
  }

  Future<UpdateCheckResult> _check({
    required String localVersion,
    required String source,
  }) async {
    if (_inFlight || _changingChannel) {
      return UpdateCheckResult.skipped('check already in flight');
    }
    final generation = _channelGeneration;
    _activeCheckGeneration = generation;
    final fork = InstallSourceResolver.current == InstallSource.github;
    bool beta = false;
    UpdateCheckResult channelChanged() =>
        UpdateCheckResult.skipped('update channel changed');
    Future<bool> channelIsCurrent() async =>
        _current(generation) &&
        beta == await betaUpdatesEnabled(localVersion: localVersion) &&
        _current(generation);
    try {
      beta = await betaUpdatesEnabled(localVersion: localVersion);
      if (!_current(generation)) return channelChanged();
      if (fork) _keepForkStatusOnly(localVersion, beta: beta);
      // The opt-in feed scans both stable and RC releases in one canonical list.
      // An incomplete scan is not a successful check or a manifest fallback.
      // Other install channels keep their original primary/fallback behavior.
      var info = beta
          ? await _fetchBeta(source)
          : await _fetchPrimary(source, fork);
      if (!await channelIsCurrent()) return channelChanged();
      if (!beta) info ??= await _fetchFallback(source, fork);
      if (!await channelIsCurrent()) return channelChanged();
      if (info == null) {
        return UpdateCheckResult.failed(
          "Couldn't reach GitHub — check network or try later",
        );
      }

      // Each feed owns a separate cache/throttle; never show an old feed.
      await _recordCheck(info.tag, fork: fork, beta: beta);
      if (!await channelIsCurrent()) return channelChanged();
      AppLog.I.info(
        'UpdateChecker[$source]: latest=${info.tag} local=$localVersion',
      );
      if (!_newer(info.tag, localVersion, fork, beta)) {
        latest.value = null;
        return UpdateCheckResult.upToDate(localVersion, checkedTag: info.tag);
      }
      final dismissed = await isDismissed(info.tag);
      if (!await channelIsCurrent()) return channelChanged();
      latest.value = info;
      // ValueNotifier listeners can synchronously switch channels or workspaces.
      if (!_current(generation) || !identical(latest.value, info)) {
        return channelChanged();
      }
      AutomationEventEmitter.I.emitUpdateAvailable(info.tag, info.htmlUrl);
      return UpdateCheckResult.newer(info, dismissed: dismissed);
    } on _NoGitHubRelease {
      if (!await channelIsCurrent()) return channelChanged();
      await _recordCheck('', fork: fork, beta: beta);
      if (!await channelIsCurrent()) return channelChanged();
      latest.value = null;
      return UpdateCheckResult.noRelease(beta: beta);
    } finally {
      if (_activeCheckGeneration == generation) _activeCheckGeneration = null;
    }
  }

  /// A failed/incomplete refresh cannot authorize a download from old JSON.
  /// Preserve cached status for a real newer release on the selected GitHub
  /// feed, but require fresh canonical release metadata to expose its APK.
  void _keepForkStatusOnly(String localVersion, {required bool beta}) {
    final previous = latest.value;
    if (previous == null) return;
    if (!_newer(previous.tag, localVersion, true, beta) ||
        previous.htmlUrl != githubOtaReleasePage(previous.tag)) {
      latest.value = null;
    } else if (previous.ota != null) {
      latest.value = UpdateInfo(
        tag: previous.tag,
        name: previous.name,
        htmlUrl: previous.htmlUrl,
      );
    }
  }

  Future<void> _recordCheck(
    String tag, {
    required bool fork,
    required bool beta,
  }) async {
    final checkedAt = DateTime.now().toUtc();
    if (beta) {
      await SettingsStorage.setVar(
        _betaCheckKey,
        checkedAt.toIso8601String(),
        flush: false,
      );
      await SettingsStorage.setVar(
        _betaCacheKey,
        tag.isEmpty ? '' : '$_betaCachePrefix$tag',
      );
      return;
    }
    await SettingsStorage.setLastUpdateCheck(checkedAt);
    await SettingsStorage.setLastKnownVersion(
      fork && tag.isNotEmpty ? '$_forkCachePrefix$tag' : tag,
    );
  }

  static bool _newer(String tag, String local, bool fork, bool beta) {
    if (!fork) return isNewer(tag, local);
    return isGitHubOtaBetaTag(tag)
        ? beta && isNewerGitHubOtaBetaTag(tag, local)
        : isNewerGitHubOtaTag(tag, local);
  }

  static String _releasePage(String tag, bool fork) =>
      fork ? githubOtaReleasePage(tag) : '$_upstreamRelease/$tag';

  /// Use the same Android ABI order as download. On non-Android clients or
  /// if the native lookup is unavailable, compatibility is checked again
  /// before any binary transfer; never assume a particular architecture.
  Future<List<String>?> _supportedOtaAbis() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      const channel = MethodChannel(PlatformChannels.otaInstaller);
      final abis = await channel
          .invokeListMethod<String>('supportedAbis')
          .timeout(const Duration(seconds: 2));
      return abis == null || abis.isEmpty ? null : abis;
    } catch (_) {
      return null;
    }
  }

  /// GitHub's release list is publication-ordered, not version-ordered.
  /// Walk canonical list pages and choose the numerically greatest eligible
  /// stable or RC. A failed/malformed/incomplete scan is a failure, never an update
  /// from an unrelated stable feed.
  Future<UpdateInfo?> _fetchBeta(String source) async {
    try {
      final abis = await _supportedOtaAbis();
      UpdateInfo? best;
      for (var page = 1; page <= _maxBetaPages; page++) {
        final uri = Uri.parse(githubOtaBetaApi).replace(
          queryParameters: {'per_page': '$_betaPageSize', 'page': '$page'},
        );
        final resp = await http
            .get(
              uri,
              headers: {
                'User-Agent': resolveAppUserAgent(),
                'Accept': 'application/vnd.github+json',
              },
            )
            .timeout(_httpTimeout);
        if (resp.statusCode != 200) {
          AppLog.I.warning(
            'UpdateChecker[$source]: beta GitHub HTTP ${resp.statusCode}',
          );
          return null;
        }
        final body = jsonDecode(resp.body);
        if (body is! List || body.length > _betaPageSize) return null;
        for (final raw in body) {
          if (raw is! Map<String, dynamic>) continue;
          final ota = GitHubOtaRelease.parse(
            raw,
            beta: raw['prerelease'] == true,
          );
          if (ota == null || !ota.canDownload) continue;
          if (abis != null && ota.selectAsset(abis) == null) continue;
          final published = raw['published_at'];
          final publishedAt = published is String
              ? DateTime.tryParse(published)
              : null;
          if (publishedAt == null) continue;
          if (best != null && !_newer(ota.tag, best.tag, true, true)) {
            continue;
          }
          final name = raw['name'];
          best = UpdateInfo(
            tag: ota.tag,
            name: name is String && name.isNotEmpty ? name : ota.tag,
            htmlUrl: githubOtaReleasePage(ota.tag),
            publishedAt: publishedAt,
            ota: ota,
            notes: GitHubOtaNotes.parse(raw['body'], tag: ota.tag),
          );
        }
        // Never follow an arbitrary Link URI. Construct the next canonical
        // page ourselves, including the exact-full-page terminal case.
        if (body.length < _betaPageSize) {
          if (best == null) throw const _NoGitHubRelease();
          return best;
        }
      }
      AppLog.I.warning('UpdateChecker[$source]: beta page limit reached');
      return null;
    } on _NoGitHubRelease {
      rethrow;
    } catch (e) {
      AppLog.I.warning('UpdateChecker[$source]: beta Github ${e.runtimeType}');
      return null;
    }
  }

  /// Primary source: api.github.com. Возвращает [UpdateInfo] на 200,
  /// `null` на любую ошибку — caller тогда пробует fallback.
  Future<UpdateInfo?> _fetchPrimary(String source, bool fork) async {
    try {
      final resp = await http
          .get(
            Uri.parse(fork ? githubOtaLatestApi : _upstreamApi),
            headers: {
              'User-Agent': resolveAppUserAgent(),
              'Accept': 'application/vnd.github+json',
            },
          )
          .timeout(_httpTimeout);
      // A public fork can have no stable GitHub Release yet. Do not silently
      // substitute an inherited upstream APK or stale manifest in that case.
      if (fork && resp.statusCode == 404) throw const _NoGitHubRelease();
      if (resp.statusCode != 200) {
        AppLog.I.warning(
          'UpdateChecker[$source]: api.github.com HTTP ${resp.statusCode} — '
          'will try fallback',
        );
        return null;
      }
      final json = jsonDecode(resp.body);
      if (json is! Map<String, dynamic>) {
        AppLog.I.warning('UpdateChecker[$source]: malformed primary JSON');
        return null;
      }
      final tag = (json['tag_name'] as String?) ?? '';
      if (tag.isEmpty) return null;
      final name = (json['name'] as String?) ?? tag;
      final ota = fork ? GitHubOtaRelease.parse(json) : null;
      if (fork && ota == null) return null;
      final publishedRaw = json['published_at'] as String?;
      final publishedAt = publishedRaw != null
          ? DateTime.tryParse(publishedRaw)
          : null;
      return UpdateInfo(
        tag: tag,
        name: name,
        htmlUrl: _releasePage(tag, fork),
        publishedAt: publishedAt,
        ota: ota,
        notes: fork ? GitHubOtaNotes.parse(json['body'], tag: tag) : null,
      );
    } on _NoGitHubRelease {
      rethrow;
    } catch (e) {
      AppLog.I.warning('UpdateChecker[$source]: api.github.com $e');
      return null;
    }
  }

  /// Fallback source: own manifest at raw.githubusercontent.com.
  /// Schema мы контролируем (см. docs/latest.json в repo). Этот endpoint
  /// CDN-кэширован GitHub'ом — anti-abuse намного лояльнее API.
  Future<UpdateInfo?> _fetchFallback(String source, bool fork) async {
    try {
      final resp = await http
          .get(
            Uri.parse(fork ? githubOtaFallbackManifest : _upstreamManifest),
            headers: {'User-Agent': resolveAppUserAgent()},
          )
          .timeout(_httpTimeout);
      if (resp.statusCode != 200) {
        AppLog.I.warning(
          'UpdateChecker[$source]: fallback HTTP ${resp.statusCode}',
        );
        return null;
      }
      final json = jsonDecode(resp.body);
      if (json is! Map<String, dynamic>) {
        AppLog.I.warning('UpdateChecker[$source]: malformed fallback JSON');
        return null;
      }
      final tag = (json['tag'] as String?) ?? '';
      if (tag.isEmpty) return null;
      final name = (json['name'] as String?) ?? tag;
      // The fork inherits upstream's file until its first stable release.
      // A fallback supplies status and the release page, not binary metadata.
      final htmlUrl = _releasePage(tag, fork);
      if (fork && (!isGitHubOtaStableTag(tag) || json['html_url'] != htmlUrl)) {
        return null;
      }
      final publishedRaw = json['published_at'] as String?;
      final publishedAt = publishedRaw != null
          ? DateTime.tryParse(publishedRaw)
          : null;
      AppLog.I.info('UpdateChecker[$source]: fallback hit tag=$tag');
      return UpdateInfo(
        tag: tag,
        name: name,
        htmlUrl: htmlUrl,
        publishedAt: publishedAt,
      );
    } catch (e) {
      AppLog.I.warning('UpdateChecker[$source]: fallback $e');
      return null;
    }
  }

  /// Persist «не показывать этот релиз» + clear notifier. Read-guard
  /// (getDismissedUpdateVersion в update-snackbar) + writer wired: вызывается
  /// из «Later»-action диалога обновления (home_dialogs.dart, §092).
  Future<void> dismissCurrent() async {
    final tag = latest.value?.tag;
    if (tag != null) await dismissTag(tag);
  }

  /// Ignore the tag actually displayed to the user. An automatic check may
  /// have found a different release while the notification was on screen.
  Future<void> dismissTag(String tag) async {
    if (InstallSourceResolver.current == InstallSource.github &&
        isGitHubOtaBetaTag(tag)) {
      await SettingsStorage.setVar(_betaDismissKey, tag);
    } else {
      await SettingsStorage.setDismissedUpdateVersion(tag);
    }
    if (latest.value?.tag == tag) latest.value = null;
  }
}

/// Снаружи иммутабельный snapshot релиза. `publishedAt` null если из cache
/// (без сетевого fetch'а).
@immutable
class UpdateInfo {
  const UpdateInfo({
    required this.tag,
    required this.name,
    required this.htmlUrl,
    this.publishedAt,
    this.ota,
    this.notes,
  });

  final String tag;
  final String name;
  final String htmlUrl;
  final DateTime? publishedAt;
  final GitHubOtaRelease? ota;
  final GitHubOtaNotes? notes;
}

/// Outcome of a check — для UI кнопки "Check now" чтобы показать toast'ом.
@immutable
class UpdateCheckResult {
  const UpdateCheckResult._({
    required this.kind,
    this.info,
    this.localVersion,
    this.checkedTag,
    this.message,
    this.dismissed = false,
    this.beta = false,
  });

  factory UpdateCheckResult.newer(UpdateInfo info, {required bool dismissed}) =>
      UpdateCheckResult._(
        kind: UpdateCheckKind.newer,
        info: info,
        dismissed: dismissed,
      );

  factory UpdateCheckResult.upToDate(String local, {String? checkedTag}) =>
      UpdateCheckResult._(
        kind: UpdateCheckKind.upToDate,
        localVersion: local,
        checkedTag: checkedTag,
      );

  factory UpdateCheckResult.noRelease({bool beta = false}) =>
      UpdateCheckResult._(kind: UpdateCheckKind.noRelease, beta: beta);

  factory UpdateCheckResult.failed(String msg) =>
      UpdateCheckResult._(kind: UpdateCheckKind.failed, message: msg);

  factory UpdateCheckResult.skipped(String msg) =>
      UpdateCheckResult._(kind: UpdateCheckKind.skipped, message: msg);

  final UpdateCheckKind kind;
  final UpdateInfo? info;
  final String? localVersion;
  final String? checkedTag;
  final String? message;
  final bool dismissed;
  final bool beta;
}

enum UpdateCheckKind { newer, upToDate, noRelease, failed, skipped }

class _NoGitHubRelease implements Exception {
  const _NoGitHubRelease();
}

/// Pure semver compare — `vX.Y.Z` vs `X.Y.Z` (или с `v`-префиксом). Возвращает
/// `true` если remote строго newer, `false` иначе или при malformed input.
///
/// Поддерживает X.Y.Z и X.Y. Не поддерживает pre-release suffix'ы
/// (`-rc1`, `-beta`) — `/releases/latest` GitHub'а возвращает только stable,
/// так что в нормальном flow таких не бывает. Если всё-таки приходит — суффикс
/// игнорируется (`v1.4.3-dirty` парсится как `1.4.3`).
bool isNewer(String remote, String local) {
  final r = _parseSemver(remote);
  final l = _parseSemver(local);
  if (r == null || l == null) return false;
  for (var i = 0; i < 3; i++) {
    final ri = i < r.length ? r[i] : 0;
    final li = i < l.length ? l[i] : 0;
    if (ri > li) return true;
    if (ri < li) return false;
  }
  return false;
}

/// Парсит `vX.Y.Z` / `X.Y.Z` / `X.Y` в `[X, Y, Z]`. Возвращает null если
/// невалидно. Игнорирует suffix после первого не-числового / не-точечного
/// символа.
List<int>? _parseSemver(String raw) {
  if (raw.isEmpty) return null;
  var s = raw.trim();
  if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
  // отрезаем суффикс типа "-dirty", "+build7", "-rc1"
  final cutAt = s.indexOf(RegExp(r'[^0-9.]'));
  if (cutAt >= 0) s = s.substring(0, cutAt);
  if (s.isEmpty) return null;
  final parts = s.split('.');
  if (parts.length < 2 || parts.length > 3) return null;
  final out = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    out.add(n);
  }
  return out;
}
