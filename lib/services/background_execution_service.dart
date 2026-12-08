import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Coordinates Android's foreground service so active LLM generations and
/// chronicle compactions keep running when the user switches to another app.
///
/// Safe no-op on non-Android platforms and in tests without a native handler.
class BackgroundExecutionService {
  BackgroundExecutionService._();

  static const MethodChannel _channel = MethodChannel('com.airp/background');

  static bool _isRunning = false;
  static String _lastText = '';

  static bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Starts, updates, or stops the foreground service idempotently.
  static Future<void> sync({
    required bool active,
    String title = 'AIRP',
    String text = 'Generating response...',
  }) async {
    if (!_isSupported) return;

    if (!active) {
      if (!_isRunning) return;
      _isRunning = false;
      _lastText = '';
      try {
        await _channel.invokeMethod<bool>('stopBackgroundTask');
      } on MissingPluginException {
        // Running inside unit/widget tests without the Android engine.
      } on PlatformException {
        // Best-effort cleanup.
      }
      return;
    }

    if (_isRunning && _lastText == text) return;
    _isRunning = true;
    _lastText = text;
    try {
      await _channel.invokeMethod<bool>('startBackgroundTask', {
        'title': title,
        'text': text,
      });
    } on MissingPluginException {
      _isRunning = false;
      _lastText = '';
    } on PlatformException {
      _isRunning = false;
      _lastText = '';
    }
  }
}
