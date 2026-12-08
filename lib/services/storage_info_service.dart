import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/chat_models.dart';
import 'session_service.dart';

/// Snapshot of AIRP's disk/app footprint and conversation storage usage.
class StorageSnapshot {
  /// Total app size (installed APK + app data on Android, or local stored
  /// preferences size on platforms without native storage lookup).
  final int appBytes;

  /// UTF-8 byte size of all saved conversations (`airp_sessions`).
  final int allConversationsBytes;

  /// UTF-8 byte size of the currently open conversation plus any local
  /// attachments referenced by its messages.
  final int currentConversationBytes;

  const StorageSnapshot({
    required this.appBytes,
    required this.allConversationsBytes,
    required this.currentConversationBytes,
  });
}

/// Computes human-readable app and conversation storage usage for display in
/// [SettingsHeader].
class StorageInfoService {
  StorageInfoService._();

  static const MethodChannel _channel = MethodChannel('com.airp/storage');

  /// Formats [bytes] into B, KB, MB, or GB.
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Computes the UTF-8 byte footprint of [messages], plus any readable local
  /// attachment files referenced by them on non-web platforms.
  static Future<int> measureMessagesBytes(List<ChatMessage> messages) async {
    if (messages.isEmpty) return 0;
    var total = utf8
        .encode(jsonEncode(messages.map((m) => m.toJson()).toList()))
        .length;
    if (!kIsWeb) {
      final seenPaths = <String>{};
      for (final msg in messages) {
        for (final path in msg.imagePaths) {
          if (path.isEmpty || !seenPaths.add(path)) continue;
          try {
            final file = File(path);
            if (await file.exists()) {
              total += await file.length();
            }
          } catch (_) {
            // Skip unreachable or transient paths.
          }
        }
      }
    }
    return total;
  }

  /// Measures app storage, total saved conversations size, and current
  /// conversation size.
  static Future<StorageSnapshot> measure({
    required List<ChatMessage> currentMessages,
  }) async {
    final currentBytes = await measureMessagesBytes(currentMessages);
    final prefs = await SharedPreferences.getInstance();
    final sessionsRaw = prefs.getString(SessionService.sessionsKey) ?? '';
    final allConversationsBytes = utf8.encode(sessionsRaw).length;

    var prefsTotalBytes = 0;
    for (final key in prefs.getKeys()) {
      final val = prefs.get(key);
      if (val is String) {
        prefsTotalBytes += utf8.encode(val).length;
      } else if (val is List<String>) {
        for (final item in val) {
          prefsTotalBytes += utf8.encode(item).length;
        }
      }
    }

    var appBytes = prefsTotalBytes;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final raw = await _channel.invokeMethod<dynamic>('getAppStorageInfo');
        if (raw is Map) {
          final apk = (raw['apkBytes'] as num?)?.toInt() ?? 0;
          final data = (raw['dataBytes'] as num?)?.toInt() ?? 0;
          if (apk + data > 0) {
            appBytes = apk + data;
          }
        }
      } on MissingPluginException {
        // Tests or non-Android engine: keep SharedPreferences fallback.
      } on PlatformException {
        // Keep SharedPreferences fallback.
      }
    }

    return StorageSnapshot(
      appBytes: appBytes,
      allConversationsBytes: allConversationsBytes,
      currentConversationBytes: currentBytes,
    );
  }
}
