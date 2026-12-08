import 'package:flutter/foundation.dart';
import '../services/update_service.dart';
import '../utils/version.dart';

class UpdateProvider extends ChangeNotifier {
  ReleaseInfo? _releaseInfo;
  bool _isChecking = false;
  bool _isDownloading = false;
  double? _downloadProgress = 0.0;
  String? _error;
  String? _statusMessage;

  ReleaseInfo? get releaseInfo => _releaseInfo;
  bool get updateAvailable => _releaseInfo != null;
  String get latestVersion => _releaseInfo?.version ?? '';
  String get releaseNotes => _releaseInfo?.changelog ?? '';
  bool get isChecking => _isChecking;
  bool get isDownloading => _isDownloading;
  double? get downloadProgress => _downloadProgress;
  String? get error => _error;
  String? get statusMessage => _statusMessage;

  Future<void> checkForUpdate({bool force = false}) async {
    if (_isChecking) return;

    if (!force) {
      final shouldCheck = await UpdateService.shouldAutoCheck();
      if (!shouldCheck) return;
    }

    _isChecking = true;
    _error = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final result = await UpdateService.checkForUpdate();
      switch (result.status) {
        case UpdateCheckStatus.available:
          final info = result.release!;
          final skipped = await UpdateService.getSkippedVersion();
          if (skipped != info.version || force) {
            _releaseInfo = info;
          }
          break;
        case UpdateCheckStatus.upToDate:
          _releaseInfo = null;
          if (force) {
            _statusMessage = 'Up to date (v$appVersion)';
          }
          break;
        case UpdateCheckStatus.error:
          if (force) {
            _error = result.errorMessage ?? 'Failed to check for updates';
          }
          break;
      }
    } catch (e) {
      if (force) {
        _error = 'Failed to check for updates: $e';
      }
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<void> downloadAndInstall() async {
    if (_isDownloading || _releaseInfo == null) return;

    _isDownloading = true;
    _downloadProgress = 0.0;
    _error = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final filePath = await UpdateService.downloadApk(
        _releaseInfo!.downloadUrl,
        (progress) {
          _downloadProgress = progress;
          notifyListeners();
        },
      );

      final status = await UpdateService.installApk(filePath);
      switch (status) {
        case ApkInstallStatus.launched:
          _statusMessage = 'Installer opened for v${_releaseInfo!.version}';
          break;
        case ApkInstallStatus.permissionRequired:
          _error =
              "Allow 'Install unknown apps' for AIRP in the settings screen "
              "that opened, then tap Update Now again.";
          break;
        case ApkInstallStatus.failed:
          _error = 'Could not launch Android installer.';
          break;
      }
    } catch (e) {
      _error = 'Download failed: $e';
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  Future<void> skipVersion() async {
    if (_releaseInfo != null) {
      await UpdateService.setSkippedVersion(_releaseInfo!.version);
      _releaseInfo = null;
      _error = null;
      _statusMessage = null;
      notifyListeners();
    }
  }

  void dismiss() {
    _releaseInfo = null;
    _error = null;
    _statusMessage = null;
    notifyListeners();
  }
}
