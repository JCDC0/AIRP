import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:airp/services/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('UpdateService version comparison', () {
    test('detects newer major version', () {
      expect(UpdateService.isNewerVersion('1.0.0', '0.8.0'), isTrue);
    });

    test('detects newer minor version', () {
      expect(UpdateService.isNewerVersion('0.9.0', '0.8.0'), isTrue);
    });

    test('detects newer patch version', () {
      expect(UpdateService.isNewerVersion('0.8.1', '0.8.0'), isTrue);
    });

    test('returns false for same version', () {
      expect(UpdateService.isNewerVersion('0.8.0', '0.8.0'), isFalse);
    });

    test('returns false for older version', () {
      expect(UpdateService.isNewerVersion('0.7.30', '0.8.0'), isFalse);
    });

    test('handles different length version strings', () {
      expect(UpdateService.isNewerVersion('0.8.1', '0.8'), isTrue);
      expect(UpdateService.isNewerVersion('0.8', '0.8.0'), isFalse);
      expect(UpdateService.isNewerVersion('0.8.0.1', '0.8.0'), isTrue);
    });

    test('handles four-component versions', () {
      expect(UpdateService.isNewerVersion('0.7.30.9', '0.7.30.8'), isTrue);
      expect(UpdateService.isNewerVersion('0.7.30.8', '0.7.30.8'), isFalse);
      expect(UpdateService.isNewerVersion('0.7.30.7', '0.7.30.8'), isFalse);
    });

    test('handles non-numeric parts gracefully', () {
      expect(UpdateService.isNewerVersion('0.8.0', '0.8.beta'), isTrue);
    });
  });

  group('UpdateService.checkForUpdate', () {
    test('returns available when newer release includes an APK asset', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'tag_name': 'v0.9.0',
            'body': 'Release notes',
            'assets': [
              {
                'name': 'airp-0.9.0.apk',
                'browser_download_url': 'https://example.com/airp-0.9.0.apk',
                'size': 1024,
              },
            ],
          }),
          200,
        ),
      );

      final result = await UpdateService.checkForUpdate(
        client: client,
        currentVersion: '0.8.4',
      );
      expect(result.status, UpdateCheckStatus.available);
      expect(result.release!.version, '0.9.0');
      expect(result.release!.downloadUrl, 'https://example.com/airp-0.9.0.apk');
    });

    test('returns upToDate when running the same four-part version', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({'tag_name': 'v0.8.3.11', 'body': '', 'assets': []}),
          200,
        ),
      );

      final result = await UpdateService.checkForUpdate(
        client: client,
        currentVersion: '0.8.3.11',
      );
      expect(result.status, UpdateCheckStatus.upToDate);
      expect(result.latestTag, '0.8.3.11');
    });

    test('returns actionable error on 404 or missing APK asset', () async {
      final notFoundClient = MockClient((_) async => http.Response('{}', 404));
      final r404 = await UpdateService.checkForUpdate(
        client: notFoundClient,
        currentVersion: '0.8.4',
      );
      expect(r404.status, UpdateCheckStatus.error);
      expect(r404.errorMessage, contains('No GitHub release'));

      final noApkClient = MockClient(
        (_) async => http.Response(
          jsonEncode({'tag_name': 'v0.9.0', 'body': '', 'assets': []}),
          200,
        ),
      );
      final rNoApk = await UpdateService.checkForUpdate(
        client: noApkClient,
        currentVersion: '0.8.4',
      );
      expect(rNoApk.status, UpdateCheckStatus.error);
      expect(rNoApk.errorMessage, contains('no APK'));
    });

    test('downloadApk rejects non-200 HTTP responses', () async {
      final client = MockClient((_) async => http.Response('Forbidden', 403));
      await expectLater(
        () => UpdateService.downloadApk(
          'https://example.com/missing.apk',
          (_) {},
          client: client,
          destinationPath: 'ignored.apk',
        ),
        throwsException,
      );
    });
  });
}
