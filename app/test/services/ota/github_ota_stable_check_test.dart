import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/update_checker.dart';

const _installed = '2.27.2';
const _tag = 'v2.27.3';
const _apk = 'LxBox-$_tag-arm64-v8a.apk';
const _published = '2026-12-27T09:00:00Z';

Map<String, dynamic> _release(String tag, {String? url}) {
  final name = 'LxBox-$tag-arm64-v8a.apk';
  final download = '$githubOtaReleases/download/$tag';
  return {
    'tag_name': tag,
    'name': 'MonetBox $tag',
    'html_url': url ?? githubOtaReleasePage(tag),
    'draft': false,
    'prerelease': false,
    'published_at': _published,
    'body': '# MonetBox $tag\n<details open><summary>English</summary>\n- **New update.** Tested.\n</details>',
    'assets': [
      {
        'name': name,
        'size': 2048,
        'state': 'uploaded',
        'browser_download_url': '$download/$name',
      },
      {
        'name': 'checksums.txt',
        'size': 256,
        'state': 'uploaded',
        'browser_download_url': '$download/checksums.txt',
      },
    ],
  };
}

/// The shape of docs/latest.json emitted only after the stable release job.
Map<String, dynamic> _manifest({String? url}) => {
  r'$schema':
      'https://github.com/$githubOtaRepository/blob/main/docs/latest.json',
  'tag': _tag,
  'name': 'MonetBox $_tag',
  'published_at': _published,
  'html_url': url ?? githubOtaReleasePage(_tag),
  'apk_url': '$githubOtaReleases/download/$_tag/LxBox-$_tag-universal.apk',
  'apk_urls': {'arm64-v8a': '$githubOtaReleases/download/$_tag/$_apk'},
  'min_supported': '1.0.0',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Uri> log;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('monetbox_stable_ota_');
    messenger.setMockMethodCallHandler(channel, (_) async => tmp.path);
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.setForTest(InstallSource.github);
    UpdateChecker.I.latest.value = null;
    log = [];
  });

  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    UpdateChecker.I.latest.value = null;
    InstallSourceResolver.resetForTest();
    messenger.setMockMethodCallHandler(channel, null);
    await tmp.delete(recursive: true);
  });

  Future<UpdateCheckResult> check(http.Response Function(Uri) response,
          {String localVersion = _installed}) =>
      http.runWithClient(
        () => UpdateChecker.I.forceCheck(localVersion: localVersion),
        () => MockClient((req) async {
          log.add(req.url);
          return response(req.url);
        }),
      );

  http.Response ok(Object payload) => http.Response(jsonEncode(payload), 200);

  test(
    'stable v2.27.3 uses only fork release API and exact checksummed asset',
    () async {
      final result = await check((_) => ok(_release(_tag)));
      expect(log.single, Uri.parse(githubOtaLatestApi));
      expect(result.kind, UpdateCheckKind.newer);
      expect(
        result.info?.htmlUrl,
        'https://github.com/quiitar/MonetBox/releases/tag/$_tag',
      );
      expect(InstallSource.github.updateUrl(_tag), result.info?.htmlUrl);
      expect(result.info?.notes?.forLanguage('en'), '• New update. Tested.');
      final ota = result.info!.ota!;
      expect(ota.versionName, '2.27.3');
      expect(ota.selectAsset(['arm64-v8a'])?.name, _apk);
      expect(
        ota.checksums?.toString(),
        '$githubOtaReleases/download/$_tag/checksums.txt',
      );
      expect(
        await SettingsStorage.getLastKnownVersion(),
        '$githubOtaRepository:$_tag',
      );
    },
  );

  test('installed 2.27.3-dev.9 sees only a higher stable release as an upgrade', () async {
    const installedDev = '2.27.3-dev.9';
    final current = await check((_) => ok(_release('v2.27.3')),
        localVersion: installedDev);
    expect(current.kind, UpdateCheckKind.upToDate);
    expect(current.checkedTag, 'v2.27.3');
    expect(current.info, isNull);
    expect(UpdateChecker.I.latest.value, isNull);
    final next = await check((_) => ok(_release('v2.27.4')),
        localVersion: installedDev);
    expect(next.kind, UpdateCheckKind.newer);
    expect(next.info?.tag, 'v2.27.4');
    expect(next.info?.ota?.selectAsset(['arm64-v8a'])?.name,
        'LxBox-v2.27.4-arm64-v8a.apk');
    expect(next.info?.ota?.checksums?.toString(),
        '$githubOtaReleases/download/v2.27.4/checksums.txt');
  });

  test('stable rate-limit fallback own manifest is status only, even with APK URLs', () async {
    final result = await check(
      (uri) => uri.host == 'api.github.com'
          ? http.Response('', 403)
          : ok(_manifest()),
    );
    expect(log, [
      Uri.parse(githubOtaLatestApi),
      Uri.parse(githubOtaFallbackManifest),
    ]);
    expect(result.kind, UpdateCheckKind.newer);
    expect(result.info?.tag, _tag);
    expect(result.info?.htmlUrl, githubOtaReleasePage(_tag));
    expect(
      result.info?.ota,
      isNull,
      reason: 'manifest metadata cannot authorize APKs',
    );
  });

  test(
    'foreign stable API and inherited upstream manifest fail closed',
    () async {
      const upstream = 'https://github.com/Leadaxe/LxBox/releases/tag/$_tag';
      final result = await check(
        (uri) => uri.host == 'api.github.com'
            ? ok(_release(_tag, url: upstream))
            : ok(_manifest(url: upstream)),
      );
      expect(log, [
        Uri.parse(githubOtaLatestApi),
        Uri.parse(githubOtaFallbackManifest),
      ]);
      expect(result.kind, UpdateCheckKind.failed);
      expect(UpdateChecker.I.latest.value, isNull);
      expect(await SettingsStorage.getLastUpdateCheck(), isNull);
    },
  );

  test(
    'failed stable refresh retains only cached canonical status, not stale APK',
    () async {
      await check((_) => ok(_release(_tag)));
      expect(UpdateChecker.I.latest.value?.ota?.canDownload, isTrue);
      final checked = await SettingsStorage.getLastUpdateCheck();
      log.clear();
      final failed = await check((_) => http.Response('', 503));
      expect(log, [
        Uri.parse(githubOtaLatestApi),
        Uri.parse(githubOtaFallbackManifest),
      ]);
      expect(failed.kind, UpdateCheckKind.failed);
      expect(UpdateChecker.I.latest.value?.tag, _tag);
      expect(UpdateChecker.I.latest.value?.htmlUrl, githubOtaReleasePage(_tag));
      expect(UpdateChecker.I.latest.value?.ota, isNull);
      expect(await SettingsStorage.getLastUpdateCheck(), checked);
      log.clear();
      await check((_) => ok(_release(_tag)));
      expect(
        UpdateChecker.I.latest.value?.ota?.canDownload,
        isTrue,
        reason: 'a complete fresh canonical check can reauthorize an APK',
      );
    },
  );

  test('failed stable refresh clears untrusted previous metadata', () async {
    UpdateChecker.I.latest.value = const UpdateInfo(
      tag: _tag,
      name: 'Inherited metadata',
      htmlUrl: 'https://github.com/Leadaxe/LxBox/releases/tag/$_tag',
    );
    final failed = await check((_) => http.Response('', 503));
    expect(failed.kind, UpdateCheckKind.failed);
    expect(UpdateChecker.I.latest.value, isNull);
  });

  test(
    'stable tags match Android version code bounds and canonical grammar',
    () {
      expect(isNewerGitHubOtaTag('v2.27.3', '2.27.3-rc.49'), isTrue);
      expect(isNewerGitHubOtaTag('v2.27.3', '2.28.0-rc.1'), isFalse);
      for (final tag in ['v2.27.3', 'v0.0.0', 'v213.99.99-hotfix48']) {
        expect(isGitHubOtaStableTag(tag), isTrue, reason: tag);
        expect(GitHubOtaRelease.parse(_release(tag)), isNotNull);
      }
      for (final tag in [
        'v02.27.3',
        'v2.027.3',
        'v2.27.03',
        'v214.0.0',
        'v2.100.0',
        'v2.0.100',
        'v2.27.3-hotfix0',
        'v2.27.3-hotfix49',
        'v2.27.3-hotfix01',
        'v2.27.3-rc.1',
        'v2.27.3-dev.1',
        '2.27.3',
        'v2.27.3\n',
      ]) {
        expect(isGitHubOtaStableTag(tag), isFalse, reason: tag);
        expect(GitHubOtaRelease.parse(_release(tag)), isNull, reason: tag);
        expect(isNewerGitHubOtaTag(tag, '0.0.0'), isFalse, reason: tag);
      }
    },
  );
}
