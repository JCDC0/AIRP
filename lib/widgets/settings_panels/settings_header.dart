import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/vfx_provider.dart';
import '../../providers/scale_provider.dart';
import '../../providers/update_provider.dart';
import '../../services/storage_info_service.dart';
import '../../utils/version.dart';

/// Header widget for the settings panel that displays the application title,
/// version number (tappable to check for updates), and app/conversation
/// storage usage.
class SettingsHeader extends StatefulWidget {
  const SettingsHeader({super.key});

  @override
  State<SettingsHeader> createState() => _SettingsHeaderState();
}

class _SettingsHeaderState extends State<SettingsHeader> {
  StorageSnapshot? _storage;
  String? _lastSignature;

  void _maybeRefreshStorage(ChatProvider chat) {
    final lastLen = chat.messages.isEmpty ? 0 : chat.messages.last.text.length;
    final sig =
        '${chat.currentSessionId}|${chat.messages.length}|$lastLen|${chat.savedSessions.length}';
    if (sig == _lastSignature) return;
    _lastSignature = sig;
    final snapshotMessages = List.of(chat.messages);
    StorageInfoService.measure(currentMessages: snapshotMessages).then((info) {
      if (!mounted) return;
      setState(() => _storage = info);
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final vfxProvider = Provider.of<VfxProvider>(context);
    final scaleProvider = Provider.of<ScaleProvider>(context);
    final chatProvider = Provider.of<ChatProvider>(context);
    _maybeRefreshStorage(chatProvider);

    final storage = _storage;
    final storageLine = storage == null
        ? 'Calculating storage...'
        : 'App: ${StorageInfoService.formatBytes(storage.appBytes)} · '
              'Chats: ${StorageInfoService.formatBytes(storage.allConversationsBytes)} · '
              'Current: ${StorageInfoService.formatBytes(storage.currentConversationBytes)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 40),
        Text(
          "Main Settings",
          style: TextStyle(
            fontSize: scaleProvider.systemFontSize + 10,
            fontWeight: FontWeight.bold,
            color: themeProvider.textColor,
            shadows: vfxProvider.enableBloom
                ? [
                    Shadow(
                      color: themeProvider.bloomGlowColor.withValues(
                        alpha: 0.9,
                      ),
                      blurRadius: 20,
                    ),
                  ]
                : [],
          ),
        ),
        GestureDetector(
          onTap: () =>
              context.read<UpdateProvider>().checkForUpdate(force: true),
          child: Text(
            "v$appVersion",
            style: TextStyle(
              fontSize: scaleProvider.systemFontSize + 4,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          storageLine,
          key: const Key('settings_storage_summary'),
          style: TextStyle(
            fontSize: scaleProvider.systemFontSize - 3,
            color: themeProvider.subtitleColor,
          ),
        ),
        const Divider(),
      ],
    );
  }
}
