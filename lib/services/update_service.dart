import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/version.dart';

class ReleaseInfo {
  final String version;
  final String changelog;
  final String downloadUrl;
  final int fileSize;

  const ReleaseInfo({
    required this.version,
    required this.changelog,
    required this.downloadUrl,
    required this.fileSize,
  });
}

enum UpdateCheckStatus { available, upToDate, error }

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final ReleaseInfo? release;
  final String? latestTag;
  final String? errorMessage;

  const UpdateCheckResult._({
    required this.status,
    this.release,
    this.latestTag,
    this.errorMessage,
  });

  factory UpdateCheckResult.available(ReleaseInfo release) =>
      UpdateCheckResult._(
        status: UpdateCheckStatus.available,
        release: release,
        latestTag: release.version,
      );

  factory UpdateCheckResult.upToDate(String latestTag) => UpdateCheckResult._(
    status: UpdateCheckStatus.upToDate,
    latestTag: latestTag,
  );

  factory UpdateCheckResult.error(String message) => UpdateCheckResult._(
    status: UpdateCheckStatus.error,
    errorMessage: message,
  );
}

enum ApkInstallStatus { launched, permissionRequired, failed }

class UpdateService {
  static const String _prefLastCheck = 'airp_update_last_check';
  static const String _prefSkippedVersion = 'airp_update_skipped_version';
  static const String _repoOwner = 'JCDC0';
  static const String _repoName = 'AIRP';
  static const Duration _checkInterval = Duration(hours: 24);
  static const Duration _requestTimeout = Duration(seconds: 15);

  static const _channel = MethodChannel('com.airp/updater');

  /// Checks GitHub Releases for a newer version than [currentVersion]
  /// (defaulting to [appVersion], the app's single source of truth).
  static Future<UpdateCheckResult> checkForUpdate({
    http.Client? client,
    String? currentVersion,
  }) async {
    final activeClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await activeClient
          .get(
            Uri.parse(
              'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest',
            ),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'AIRP-Android-App',
            },
          )
          .timeout(_requestTimeout);

      if (response.statusCode == 404) {
        return UpdateCheckResult.error('No GitHub release published yet.');
      }
      if (response.statusCode != 200) {
        return UpdateCheckResult.error(
          'Update check failed (HTTP ${response.statusCode}).',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = (json['tag_name'] as String?)?.replaceAll(
        RegExp(r'^[vV]'),
        '',
      );
      if (tagName == null || tagName.isEmpty) {
        return UpdateCheckResult.error('Latest release is missing a version tag.');
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefLastCheck,
        DateTime.now().toIso8601String(),
      );

      final localVersion = currentVersion ?? appVersion;
      if (!isNewerVersion(tagName, localVersion)) {
        return UpdateCheckResult.upToDate(tagName);
      }

      final assets = json['assets'] as List<dynamic>? ?? [];
      final apkAssets = assets.cast<Map<String, dynamic>>().where(
        (a) => (a['name'] as String? ?? '').toLowerCase().endsWith('.apk'),
      );
      if (apkAssets.isEmpty) {
        return UpdateCheckResult.error(
          'Release v$tagName has no APK asset attached.',
        );
      }

      final asset = apkAssets.first;
      final downloadUrl = asset['browser_download_url'] as String? ?? '';
      if (downloadUrl.isEmpty) {
        return UpdateCheckResult.error(
          'Release v$tagName APK has no download URL.',
        );
      }

      return UpdateCheckResult.available(
        ReleaseInfo(
          version: tagName,
          changelog: json['body'] as String? ?? '',
          downloadUrl: downloadUrl,
          fileSize: (asset['size'] as num?)?.toInt() ?? 0,
        ),
      );
    } catch (e) {
      return UpdateCheckResult.error('Update check failed: $e');
    } finally {
      if (ownsClient) activeClient.close();
    }
  }

  static bool isNewerVersion(String remote, String local) {
    final cleanRemote = remote.replaceAll(RegExp(r'^[vV]'), '').trim();
    final cleanLocal = local.replaceAll(RegExp(r'^[vV]'), '').trim();

    final remoteBase = cleanRemote.split('-').first.split('+').first;
    final localBase = cleanLocal.split('-').first.split('+').first;

    final remoteParts =
        remoteBase.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final localParts =
        localBase.split('.').map((s) => int.tryParse(s) ?? 0).toList();

    final maxLen = remoteParts.length > localParts.length
        ? remoteParts.length
        : localParts.length;

    for (int i = 0; i < maxLen; i++) {
      final r = i < remoteParts.length ? remoteParts[i] : 0;
      final l = i < localParts.length ? localParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }

    final localHasPreRelease =
        cleanLocal.contains('-') || RegExp(r'[a-zA-Z]').hasMatch(cleanLocal);
    final remoteHasPreRelease =
        cleanRemote.contains('-') || RegExp(r'[a-zA-Z]').hasMatch(cleanRemote);
    if (localHasPreRelease && !remoteHasPreRelease) {
      return true;
    }

    return false;
  }

  static Future<bool> shouldAutoCheck() async {
    final prefs = await SharedPreferences.getInstance();
    final lastCheckStr = prefs.getString(_prefLastCheck);
    if (lastCheckStr == null) return true;

    final lastCheck = DateTime.tryParse(lastCheckStr);
    if (lastCheck == null) return true;

    return DateTime.now().difference(lastCheck) >= _checkInterval;
  }

  static Future<String?> getSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefSkippedVersion);
  }

  static Future<void> setSkippedVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSkippedVersion, version);
  }

  static Future<String> downloadApk(
    String url,
    void Function(double? progress) onProgress, {
    http.Client? client,
    String? destinationPath,
  }) async {
    final request = http.Request('GET', Uri.parse(url));
    request.headers['User-Agent'] = 'AIRP-Android-App';
    final activeClient = client ?? http.Client();
    final ownsClient = client == null;
    File? targetFile;

    try {
      final response = await activeClient.send(request).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode} while downloading APK');
      }

      final contentLength = response.contentLength ?? 0;
      final filePath =
          destinationPath ?? '${(await getTemporaryDirectory()).path}/update.apk';
      targetFile = File(filePath);
      final sink = targetFile.openWrite();

      int received = 0;
      if (contentLength <= 0) {
        onProgress(null);
      }
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (contentLength > 0) {
            onProgress((received / contentLength).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (received == 0) {
        throw Exception('Downloaded APK was empty');
      }
      return filePath;
    } catch (e) {
      if (targetFile != null && await targetFile.exists()) {
        try {
          await targetFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (ownsClient) activeClient.close();
    }
  }

  static Future<ApkInstallStatus> installApk(String filePath) async {
    try {
      final result = await _channel.invokeMethod<dynamic>(
        'installApk',
        {'filePath': filePath},
      );
      if (result == 'launched' || result == true) {
        return ApkInstallStatus.launched;
      }
      if (result == 'permission_required') {
        return ApkInstallStatus.permissionRequired;
      }
      return ApkInstallStatus.failed;
    } on PlatformException {
      return ApkInstallStatus.failed;
    } on MissingPluginException {
      return ApkInstallStatus.failed;
    }
  }
}
