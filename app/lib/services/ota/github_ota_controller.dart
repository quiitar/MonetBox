import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../vpn/platform_channels.dart';
import '../install_source.dart';
import 'github_ota_download.dart';
import 'github_ota_release.dart';

enum OtaPhase {
  idle,
  downloading,
  verifying,
  ready,
  installing,
  permissionRequired,
  installCanceled,
  installed,
  failed,
}

enum OtaProblem {
  network,
  integrity,
  storage,
  incompatible,
  package,
  version,
  signature,
  installer,
}

enum OtaInstallResult { permission, canceled, installed }

/// Only the Android package manager can validate the archive's package,
/// signatures and numeric version as they apply to the currently installed app.
abstract interface class OtaPlatform {
  Future<List<String>> supportedAbis();
  Future<void> validate(File file, String versionName);
  Future<OtaInstallResult> install(File file, String versionName);
  Future<void> openInstallPermissionSettings();
}

class AndroidOtaPlatform implements OtaPlatform {
  const AndroidOtaPlatform();

  static const channel = MethodChannel(PlatformChannels.otaInstaller);

  @override
  Future<List<String>> supportedAbis() async =>
      await channel.invokeListMethod<String>('supportedAbis') ?? const [];

  @override
  Future<void> validate(File file, String versionName) =>
      channel.invokeMethod<void>('validateApk', {
        'path': file.path,
        'versionName': versionName,
      });

  @override
  Future<OtaInstallResult> install(File file, String versionName) async =>
      switch (await channel.invokeMethod<String>('installApk', {
        'path': file.path,
        'versionName': versionName,
      })) {
        'permission' => OtaInstallResult.permission,
        'canceled' => OtaInstallResult.canceled,
        'installed' => OtaInstallResult.installed,
        _ => throw PlatformException(code: 'INSTALLER'),
      };

  @override
  Future<void> openInstallPermissionSettings() =>
      channel.invokeMethod<void>('openInstallPermissionSettings');
}

/// One pending transfer / package for the app, shared by Settings and About.
/// Download, Android permission settings and installation are distinct user
/// actions. A completed download never launches the system installer itself.
class GitHubOtaController extends ChangeNotifier {
  GitHubOtaController({
    OtaPlatform? platform,
    GitHubOtaDownload Function()? createDownload,
    bool Function()? allowed,
  }) : _platform = platform ?? const AndroidOtaPlatform(),
       _createDownload = createDownload ?? GitHubOtaDownload.new,
       _allowed = allowed ?? isSupported;

  static final I = GitHubOtaController();

  static bool isSupported() =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      InstallSourceResolver.current == InstallSource.github;

  final OtaPlatform _platform;
  final GitHubOtaDownload Function() _createDownload;
  final bool Function() _allowed;
  GitHubOtaDownload? _transfer;
  File? _readyFile;
  bool _cancelRequested = false;
  String? _tag;
  OtaPhase _phase = OtaPhase.idle;
  OtaProblem? _problem;
  double? _progress;

  String? get tag => _tag;
  OtaPhase get phase => _phase;
  OtaProblem? get problem => _problem;
  double? get progress => _progress;
  bool get busy => switch (_phase) {
    OtaPhase.downloading || OtaPhase.verifying || OtaPhase.installing => true,
    _ => false,
  };
  bool get canInstall => _readyFile != null && !busy;

  void _set(OtaPhase phase, [OtaProblem? problem]) {
    _phase = phase;
    _problem = problem;
    notifyListeners();
  }

  Future<void> download(GitHubOtaRelease release) async {
    if (!_allowed() || busy || !release.canDownload) return;
    final previous = _readyFile;
    _readyFile = null;
    _tag = release.tag;
    _cancelRequested = false;
    _progress = null;
    _set(OtaPhase.downloading);
    File? staged;
    var next = OtaPhase.idle;
    OtaProblem? problem;
    try {
      if (previous != null) await GitHubOtaDownload.discard(previous.parent);
      if (_cancelRequested) return;
      final abis = await _platform.supportedAbis();
      if (_cancelRequested) return;
      final asset = release.selectAsset(abis);
      if (asset == null) {
        next = OtaPhase.failed;
        problem = OtaProblem.incompatible;
        return;
      }
      final transfer = _transfer = _createDownload();
      staged = await transfer.fetch(
        release,
        asset,
        onProgress: (progress) {
          if (_cancelRequested) return;
          _progress = progress;
          notifyListeners();
        },
      );
      if (_cancelRequested) return;
      _set(OtaPhase.verifying);
      await _platform.validate(staged, release.versionName);
      if (_cancelRequested) return;
      _readyFile = staged;
      next = OtaPhase.ready;
    } on OtaDownloadFailure catch (failure) {
      problem = switch (failure.problem) {
        OtaDownloadProblem.canceled => null,
        OtaDownloadProblem.network => OtaProblem.network,
        OtaDownloadProblem.integrity => OtaProblem.integrity,
        OtaDownloadProblem.storage => OtaProblem.storage,
      };
      next = problem == null ? OtaPhase.idle : OtaPhase.failed;
    } on PlatformException catch (failure) {
      problem = _platformProblem(failure.code);
      next = OtaPhase.failed;
    } catch (_) {
      problem = OtaProblem.installer;
      next = OtaPhase.failed;
    } finally {
      _transfer = null;
      if (staged != null && _readyFile == null) {
        await GitHubOtaDownload.discard(staged.parent);
      }
      _set(
        _cancelRequested ? OtaPhase.idle : next,
        _cancelRequested ? null : problem,
      );
    }
  }

  void cancel() {
    if (_phase != OtaPhase.downloading && _phase != OtaPhase.verifying) return;
    _cancelRequested = true;
    _transfer?.cancel();
  }

  Future<void> install(GitHubOtaRelease release) async {
    final prepared = _readyFile;
    if (!_allowed() || busy || prepared == null || _tag != release.tag) return;
    _set(OtaPhase.installing);
    try {
      final result = await _platform.install(prepared, release.versionName);
      switch (result) {
        case OtaInstallResult.permission:
          _set(OtaPhase.permissionRequired);
        case OtaInstallResult.canceled:
          _set(OtaPhase.installCanceled);
        case OtaInstallResult.installed:
          _readyFile = null;
          await GitHubOtaDownload.discard(prepared.parent);
          _set(OtaPhase.installed);
      }
    } on PlatformException catch (failure) {
      final problem = _platformProblem(failure.code);
      if (problem != OtaProblem.installer) {
        _readyFile = null;
        await GitHubOtaDownload.discard(prepared.parent);
      }
      _set(OtaPhase.failed, problem);
    } catch (_) {
      _set(OtaPhase.failed, OtaProblem.installer);
    }
  }

  Future<void> openPermissionSettings() async {
    if (!_allowed() || _phase != OtaPhase.permissionRequired) return;
    try {
      await _platform.openInstallPermissionSettings();
    } catch (_) {
      if (_phase == OtaPhase.permissionRequired) {
        _set(OtaPhase.failed, OtaProblem.installer);
      }
    }
  }

  static OtaProblem _platformProblem(String code) => switch (code) {
    'PACKAGE' => OtaProblem.package,
    'VERSION' => OtaProblem.version,
    'SIGNATURE' => OtaProblem.signature,
    'INCOMPATIBLE' => OtaProblem.incompatible,
    'FILE' => OtaProblem.storage,
    _ => OtaProblem.installer,
  };
}
