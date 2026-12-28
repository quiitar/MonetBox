import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/services/ota/github_ota_controller.dart';
import 'package:lxbox/services/ota/github_ota_download.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';

void main() {
  const tag = 'v2.28.0';
  const name = 'LxBox-$tag-arm64-v8a.apk';
  final body = [1, 2, 3];
  final release = GitHubOtaRelease.parse({
    'tag_name': tag,
    'html_url': githubOtaReleasePage(tag),
    'draft': false,
    'prerelease': false,
    'assets': [
      {
        'name': name,
        'state': 'uploaded',
        'size': body.length,
        'browser_download_url': '$githubOtaReleases/download/$tag/$name',
        'digest': 'sha256:${sha256.convert(body)}',
      },
    ],
  })!;
  late Directory cache;
  late _FakePlatform platform;
  late GitHubOtaController update;
  late int downloadStarts;
  late bool currentOffer;
  Future<http.Response> Function(http.Request)? respond;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('lxbox_ota');
    platform = _FakePlatform();
    downloadStarts = 0;
    currentOffer = true;
    respond = null;
    update = GitHubOtaController(
      allowed: () => true,
      isCurrentRelease: (_) => currentOffer,
      platform: platform,
      createDownload: () {
        downloadStarts++;
        return GitHubOtaDownload(
          client: MockClient((request) async {
            final response = respond;
            return response == null
                ? http.Response.bytes(body, 200)
                : await response(request);
          }),
          cacheDirectory: () async => cache,
        );
      },
    );
  });

  tearDown(() async {
    update.dispose();
    await cache.delete(recursive: true);
  });

  test('download validates but never calls the installer', () async {
    await update.download(release);
    expect(update.phase, OtaPhase.ready);
    expect(platform.validations, 1);
    expect(platform.installs, 0);
    expect(update.canInstall, isTrue);

    await update.install(release);
    expect(platform.installs, 1);
    expect(update.phase, OtaPhase.installCanceled);
    expect(update.canInstall, isTrue);
  });

  test('a revoked offer cannot start a transfer or install a staged APK', () async {
    currentOffer = false;
    await update.download(release);
    expect(downloadStarts, 0);
    currentOffer = true;
    await update.download(release);
    expect(update.canInstall, isTrue);
    currentOffer = false;
    expect(update.canInstall, isFalse);
    await update.install(release);
    expect(platform.installs, 0);
    expect(update.phase, OtaPhase.idle);
    expect(await cache.list(recursive: true).where((entity) => entity is File).toList(), isEmpty);
  });

  test('revocation while downloading prevents verification and deletes file', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    respond = (_) {
      started.complete();
      return pending.future;
    };
    final first = update.download(release);
    await started.future;
    currentOffer = false;
    pending.complete(http.Response.bytes(body, 200));
    await first;
    expect(update.phase, OtaPhase.idle);
    expect(platform.validations, 0);
    expect(update.canInstall, isFalse);
    expect(await cache.list(recursive: true).where((entity) => entity is File).toList(), isEmpty);
  });

  test('native installer failure after offer revocation discards the APK', () async {
    await update.download(release);
    final pending = Completer<OtaInstallResult>();
    final started = Completer<void>();
    platform.installOverride = () {
      started.complete();
      return pending.future;
    };
    final installation = update.install(release);
    await started.future;
    currentOffer = false;
    update.revokeStaleOffer();
    pending.completeError(PlatformException(code: 'INSTALLER'));
    await installation;
    expect(update.phase, OtaPhase.idle);
    expect(update.canInstall, isFalse);
    expect(await cache.list(recursive: true).where((entity) => entity is File).toList(), isEmpty);
  });

  test('concurrent callers cannot start a second transfer', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    respond = (_) {
      started.complete();
      return pending.future;
    };
    final first = update.download(release);
    await started.future;
    await update.download(release);
    expect(downloadStarts, 1);
    pending.complete(http.Response.bytes(body, 200));
    await first;
    expect(update.phase, OtaPhase.ready);
  });

  test('a wrong package cannot be passed to Android installer', () async {
    platform.validationError = 'PACKAGE';
    await update.download(release);
    expect(update.problem, OtaProblem.package);
    expect(update.canInstall, isFalse);
    await update.install(release);
    expect(platform.installs, 0);
    expect(
      await cache
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList(),
      isEmpty,
    );
  });

  test('permission handoff never retries installation automatically', () async {
    platform.installResult = OtaInstallResult.permission;
    await update.download(release);
    await update.install(release);
    expect(update.phase, OtaPhase.permissionRequired);
    await update.openPermissionSettings();
    expect(platform.permissionSettingsOpened, 1);
    expect(platform.installs, 1);
    platform.installResult = OtaInstallResult.canceled;
    await update.install(release);
    expect(platform.installs, 2);
    expect(update.phase, OtaPhase.installCanceled);
  });

  test('cancel before the payload arrives then retry', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    respond = (_) {
      started.complete();
      return pending.future;
    };
    final first = update.download(release);
    await started.future;
    update.cancel();
    pending.complete(http.Response.bytes(body, 200));
    await first;
    expect(update.phase, OtaPhase.idle);
    expect(platform.validations, 0);
    expect(
      await cache
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList(),
      isEmpty,
    );

    respond = null;
    await update.download(release);
    expect(update.phase, OtaPhase.ready);
    expect(downloadStarts, 2);
  });
}

class _FakePlatform implements OtaPlatform {
  int validations = 0;
  int installs = 0;
  int permissionSettingsOpened = 0;
  String? validationError;
  OtaInstallResult installResult = OtaInstallResult.canceled;
  Future<OtaInstallResult> Function()? installOverride;

  @override
  Future<List<String>> supportedAbis() async => ['arm64-v8a'];

  @override
  Future<void> validate(File file, String versionName) async {
    expect(await file.exists(), isTrue);
    expect(versionName, '2.28.0');
    validations++;
    if (validationError case final error?) throw PlatformException(code: error);
  }

  @override
  Future<OtaInstallResult> install(File file, String versionName) async {
    expect(await file.exists(), isTrue);
    installs++;
    return installOverride == null ? installResult : await installOverride!();
  }

  @override
  Future<void> openInstallPermissionSettings() async =>
      permissionSettingsOpened++;
}
