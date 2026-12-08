import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/chat_models.dart';
import '../providers/chat_provider.dart';
import '../providers/vfx_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/search_provider.dart' show ChatSearchProvider;
import '../utils/message_window.dart';
import 'message_bubble.dart';
import 'crt_screen.dart';
import 'effects_overlay.dart';

/// A widget that displays a list of chat messages with interactive capabilities.
///
/// This widget handles rendering the message bubbles, background effects,
/// and the long-press menu for message actions like copy, edit, and delete.
class ChatMessagesList extends StatefulWidget {
  /// Controller for managing the scroll position of the message list.
  final ScrollController scrollController;

  /// Controller for handling zoom and pan transformations.
  final TransformationController transformationController;

  /// Whether zoom/pan is enabled on the InteractiveViewer.
  final bool isZoomEnabled;

  const ChatMessagesList({
    super.key,
    required this.scrollController,
    required this.transformationController,
    this.isZoomEnabled = true,
  });

  @override
  State<ChatMessagesList> createState() => ChatMessagesListState();
}

class ChatMessagesListState extends State<ChatMessagesList> {
  /// Per-message keys (keyed by real message index) used to anchor scrolling
  /// during window slides and in-chat Find.
  final Map<int, GlobalKey> _messageKeys = {};

  GlobalKey _keyFor(int index) => _messageKeys.putIfAbsent(
    index,
    () => GlobalKey(debugLabel: 'msg-$index'),
  );

  /// True for a moment after [pointAtChronicle], making the chronicle glow
  /// (`MessageBubble.isPointedAt`).
  bool _chronicleFlash = false;
  Timer? _flashTimer;

  String? _trackedSessionId;
  int _lastTotalCount = 0;
  MessageWindow _window = const MessageWindow(start: 0, end: 0);
  bool _isShiftingWindow = false;
  DateTime _lastWindowShiftAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Current visible slice `[start, end)` for diagnostics and testing.
  @visibleForTesting
  MessageWindow get visibleWindow => _window;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant ChatMessagesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_handleScroll);
      widget.scrollController.addListener(_handleScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_handleScroll);
    _flashTimer?.cancel();
    super.dispose();
  }

  void _handleScroll() {
    if (!mounted || _isShiftingWindow) return;
    final controller = widget.scrollController;
    if (!controller.hasClients) return;
    final pos = controller.position;
    if (pos.maxScrollExtent <= 0) return;

    final now = DateTime.now();
    if (now.difference(_lastWindowShiftAt) < const Duration(milliseconds: 220)) {
      return;
    }

    final total = Provider.of<ChatProvider>(
      context,
      listen: false,
    ).messages.length;
    if (total == 0) return;

    if (_window.hasOlder && pos.pixels <= 80) {
      _loadOlder(total);
    } else if (_window.hasNewer(total) &&
        pos.pixels >= pos.maxScrollExtent - 80) {
      _loadNewer(total);
    }
  }

  void _pruneKeys() {
    _messageKeys.removeWhere((k, _) => !_window.contains(k));
  }

  void _loadOlder(int total) {
    final next = _window.loadOlder(total);
    if (next == null) return;
    _isShiftingWindow = true;
    _lastWindowShiftAt = DateTime.now();
    setState(() {
      _window = next.window;
      _pruneKeys();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _messageKeys[next.anchorIndex]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.08,
          duration: Duration.zero,
        );
      }
      _isShiftingWindow = false;
    });
  }

  void _loadNewer(int total) {
    final next = _window.loadNewer(total);
    if (next == null) return;
    _isShiftingWindow = true;
    _lastWindowShiftAt = DateTime.now();
    setState(() {
      _window = next.window;
      _pruneKeys();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _messageKeys[next.anchorIndex]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.92,
          duration: Duration.zero,
        );
      }
      _isShiftingWindow = false;
    });
  }

  /// Jumps cleanly to the bottom of the live tail, settling across two frames
  /// so tall Markdown bubbles cannot leave the viewport stranded mid-chat.
  void jumpToBottomSettled({bool animate = false}) {
    final total = Provider.of<ChatProvider>(
      context,
      listen: false,
    ).messages.length;
    final tail = MessageWindow.tail(total);
    final shifted = _window != tail;
    _isShiftingWindow = true;
    _lastWindowShiftAt = DateTime.now();
    if (shifted) {
      setState(() {
        _window = tail;
        _pruneKeys();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = widget.scrollController;
      if (!controller.hasClients) {
        _isShiftingWindow = false;
        return;
      }
      if (animate && !shifted) {
        controller
            .animateTo(
              controller.position.maxScrollExtent,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOut,
            )
            .whenComplete(() => _isShiftingWindow = false);
        return;
      }
      controller.jumpTo(controller.position.maxScrollExtent);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (controller.hasClients &&
            controller.position.pixels <
                controller.position.maxScrollExtent - 2.0) {
          controller.jumpTo(controller.position.maxScrollExtent);
        }
        _isShiftingWindow = false;
      });
    });
  }

  /// Shifts the window to the top of the conversation and scrolls to index 0.
  void scrollToTop() {
    final total = Provider.of<ChatProvider>(
      context,
      listen: false,
    ).messages.length;
    final head = MessageWindow.head(total);
    final shifted = _window != head;
    final controller = widget.scrollController;
    if (shifted) {
      _isShiftingWindow = true;
      _lastWindowShiftAt = DateTime.now();
      if (controller.hasClients) {
        controller.jumpTo(controller.position.minScrollExtent);
      }
      setState(() {
        _window = head;
        _pruneKeys();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (controller.hasClients) {
        if (shifted) {
          controller.jumpTo(controller.position.minScrollExtent);
        } else {
          controller.animateTo(
            controller.position.minScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
      _isShiftingWindow = false;
    });
  }

  /// Snaps the window to the live tail (last 10 blocks) and scrolls to bottom.
  void scrollToBottom() {
    jumpToBottomSettled(animate: true);
  }

  /// Scrolls to the top of the conversation, where the chronicle is pinned,
  /// and makes it glow so the eye lands on it.
  void pointAtChronicle() {
    final total = Provider.of<ChatProvider>(
      context,
      listen: false,
    ).messages.length;
    final head = MessageWindow.head(total);
    final shifted = _window != head;
    final controller = widget.scrollController;
    if (shifted) {
      _isShiftingWindow = true;
      _lastWindowShiftAt = DateTime.now();
      if (controller.hasClients) {
        controller.jumpTo(controller.position.minScrollExtent);
      }
      setState(() {
        _window = head;
        _pruneKeys();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!controller.hasClients) {
        _isShiftingWindow = false;
        return;
      }
      void flash() {
        _isShiftingWindow = false;
        if (!mounted) return;
        setState(() => _chronicleFlash = true);
        _flashTimer?.cancel();
        _flashTimer = Timer(const Duration(milliseconds: 2400), () {
          if (mounted) setState(() => _chronicleFlash = false);
        });
      }

      if (shifted) {
        controller.jumpTo(controller.position.minScrollExtent);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (controller.hasClients &&
              controller.position.pixels !=
                  controller.position.minScrollExtent) {
            controller.jumpTo(controller.position.minScrollExtent);
          }
          flash();
        });
      } else {
        controller
            .animateTo(
              controller.position.minScrollExtent,
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(flash);
      }
    });
  }

  /// Scrolls the message at [index] into view. Used by the in-chat find bar
  /// to follow the current match, shifting the window if [index] is outside it.
  void scrollToMessage(int index) {
    final total = Provider.of<ChatProvider>(
      context,
      listen: false,
    ).messages.length;
    if (index < 0 || index >= total) return;
    if (!_window.contains(index)) {
      _isShiftingWindow = true;
      _lastWindowShiftAt = DateTime.now();
      setState(() {
        _window = MessageWindow.around(index, total);
        _pruneKeys();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _messageKeys[index]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.4,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      _isShiftingWindow = false;
    });
  }

  void _showEditDialog(BuildContext context, int index) {
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    if (chatProvider.isLoading) {
      return;
    }
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final message = chatProvider.messages[index];
    final readOnlyReasoning = chatProvider.getReadOnlyReasoningForEdit(message);
    final TextEditingController editController = TextEditingController(
      text: chatProvider.getEditableMessageText(message),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: themeProvider.dropdownColor,
        title: Text(
          "Edit Message",
          style: TextStyle(color: themeProvider.textColor),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (readOnlyReasoning.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: themeProvider.containerFillColor,
                    border: Border.all(color: themeProvider.borderColor),
                  ),
                  child: Text(
                    'Reasoning is read-only.',
                    style: TextStyle(
                      color: themeProvider.subtitleColor,
                      fontStyle: FontStyle.italic,
                      fontSize: 12,
                    ),
                  ),
                ),
              TextField(
                controller: editController,
                maxLines: null,
                style: TextStyle(color: themeProvider.subtitleColor),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: themeProvider.containerFillColor,
                  labelText: 'Visible response',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              chatProvider.editMessage(index, editController.text);
              Navigator.pop(context);
            },
            child: Text(
              "Save",
              style: TextStyle(color: themeProvider.textColor),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteMessage(BuildContext context, int index) {
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    if (chatProvider.isLoading) {
      return;
    }
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: themeProvider.dropdownColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Delete Message?",
          style: TextStyle(color: themeProvider.textColor),
        ),
        content: Text(
          "This cannot be undone.",
          style: TextStyle(color: themeProvider.subtitleColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              Navigator.pop(context);
              chatProvider.deleteMessage(index);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Message deleted"),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(milliseconds: 1000),
                ),
              );
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _confirmRegenerate(BuildContext context, int index) {
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    if (chatProvider.isLoading) {
      return;
    }
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: themeProvider.dropdownColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Regenerate?",
          style: TextStyle(color: themeProvider.textColor),
        ),
        content: Text(
          "This will keep this message as a version and generate a new response. Previous responses will be accessible via the version counter.",
          style: TextStyle(color: themeProvider.subtitleColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.greenAccent),
            onPressed: () {
              Navigator.pop(context);
              chatProvider.regenerateResponse(index);
            },
            child: Text(
              "Regenerate",
              style: TextStyle(color: themeProvider.onAccentColor),
            ),
          ),
        ],
      ),
    );
  }

  void _handleBranchConversation(BuildContext context, int index) {
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);

    // Create a new branch from the selected message
    final newSessionId = chatProvider.createBranchFromMessage(index);

    if (newSessionId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Failed to branch conversation"),
          duration: Duration(milliseconds: 1500),
        ),
      );
      return;
    }

    // Find and switch to the newly created session
    final newSession = chatProvider.savedSessions.firstWhere(
      (s) => s.id == newSessionId,
      orElse: () => ChatSessionData(
        id: newSessionId,
        title: "Branched Conversation",
        messages: [],
        modelName: chatProvider.selectedModel,
        tokenCount: 0,
        systemInstruction: "",
      ),
    );

    // Auto-switch into the branched conversation
    chatProvider.loadSession(newSession);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Switched to branched conversation"),
        behavior: SnackBarBehavior.floating,
        duration: Duration(milliseconds: 1500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final vfxProvider = Provider.of<VfxProvider>(context);
    final chatProvider = Provider.of<ChatProvider>(context);
    final searchProvider = Provider.of<ChatSearchProvider>(context);
    final messages = chatProvider.messages;
    if (chatProvider.currentSessionId != _trackedSessionId) {
      _trackedSessionId = chatProvider.currentSessionId;
      _messageKeys.clear();
      _window = MessageWindow.tail(messages.length);
      _lastTotalCount = messages.length;
    } else if (messages.length != _lastTotalCount) {
      final wasAtTail = _window.end >= _lastTotalCount;
      _window = _window.syncForTotal(messages.length, wasAtTail: wasAtTail);
      _lastTotalCount = messages.length;
      _pruneKeys();
    }

    final hasOlderBanner = _window.hasOlder;
    final hasNewerBanner = _window.hasNewer(messages.length);
    final showTypingIndicator = _showTypingIndicator(chatProvider, vfxProvider);
    final bool showVirtualAiTypingBubble =
        !hasNewerBanner &&
        showTypingIndicator &&
        (messages.isEmpty || messages.last.isUser);

    final int? currentMatchMessageIndex =
        searchProvider.currentMatchMessageIndex;
    final Set<int> matchMessageIndices = searchProvider.matchMessageIndices;
    final String searchQuery = searchProvider.query;

    final int listItemCount =
        (hasOlderBanner ? 1 : 0) +
        _window.count +
        (showVirtualAiTypingBubble ? 1 : 0) +
        (hasNewerBanner ? 1 : 0);

    return InteractiveViewer(
      transformationController: widget.transformationController,
      scaleEnabled: widget.isZoomEnabled,
      panEnabled: widget.isZoomEnabled,
      minScale: 1.0,
      maxScale: 5.0,
      child: CrtScreen(
        enabled: vfxProvider.enableCrt,
        intensity: vfxProvider.crtIntensity,
        scanlines: vfxProvider.crtScanlines,
        fisheye: vfxProvider.crtFisheye,
        child: Stack(
          children: [
            Positioned.fill(
              child: Image(
                image: vfxProvider.currentImageProvider,
                fit: BoxFit.cover,
              ),
            ),
            Positioned.fill(
              child: Container(
                color: Colors.black.withAlpha(
                  (vfxProvider.backgroundOpacity * 255).round(),
                ),
              ),
            ),

            Positioned.fill(
              child: EffectsOverlay(
                showMotes: vfxProvider.enableMotes,
                showRain: vfxProvider.enableRain,
                showFireflies: vfxProvider.enableFireflies,
                effectColor: themeProvider.bloomGlowColor,
                motesDensity: vfxProvider.motesDensity.toDouble(),
                rainIntensity: vfxProvider.rainIntensity.toDouble(),
                firefliesCount: vfxProvider.firefliesCount.toDouble(),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      controller: widget.scrollController,
                      itemCount: listItemCount,
                      padding: const EdgeInsets.only(bottom: 120),
                      itemBuilder: (context, itemIndex) {
                        var cursor = itemIndex;
                        if (hasOlderBanner) {
                          if (cursor == 0) {
                            return _buildWindowBanner(
                              key: const Key('load_older_messages_banner'),
                              theme: themeProvider,
                              icon: Icons.keyboard_arrow_up,
                              label:
                                  '${_window.olderCount} older messages above (scroll up or tap)',
                              onTap: () => _loadOlder(messages.length),
                            );
                          }
                          cursor -= 1;
                        }

                        if (cursor < _window.count) {
                          final index = _window.start + cursor;
                          final message = messages[index];
                          final bool isLastMessage =
                              index == messages.length - 1;
                          return MessageBubble(
                            key: _keyFor(index),
                            msg: message,
                            isSearchCurrent: currentMatchMessageIndex == index,
                            isPointedAt:
                                _chronicleFlash && message.isChronicle,
                            isSearchMatch: matchMessageIndices.contains(index),
                            searchQuery: searchQuery,
                            isCurrentSearchMessage:
                                currentMatchMessageIndex == index,
                            showTypingIndicator:
                                showTypingIndicator &&
                                isLastMessage &&
                                !message.isUser,
                            onCopy: () {
                              Clipboard.setData(
                                ClipboardData(text: messages[index].text),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Copied!"),
                                  duration: Duration(milliseconds: 600),
                                ),
                              );
                            },
                            // The chronicle is edited through its own flow and
                            // removed only by detaching it, so it offers no
                            // destructive control. Hiding them is cosmetic:
                            // ChatProvider refuses these for a chronicle too.
                            onEdit:
                                (chatProvider.isLoading || message.isChronicle)
                                ? null
                                : () => _showEditDialog(context, index),
                            onRegenerate:
                                (!isLastMessage ||
                                    chatProvider.isLoading ||
                                    message.isChronicle)
                                ? null
                                : () => _confirmRegenerate(context, index),
                            onDelete:
                                (chatProvider.isLoading || message.isChronicle)
                                ? null
                                : () => _confirmDeleteMessage(context, index),
                            onNextVersion:
                                message.regenerationVersions.length > 1 &&
                                    !message.isUser &&
                                    !chatProvider.isLoading
                                ? () => chatProvider.nextMessageVersion(index)
                                : null,
                            onPreviousVersion:
                                message.regenerationVersions.length > 1 &&
                                    !message.isUser &&
                                    !chatProvider.isLoading
                                ? () =>
                                      chatProvider.previousMessageVersion(index)
                                : null,
                            onBranch: !message.isUser
                                ? () =>
                                      _handleBranchConversation(context, index)
                                : null,
                          );
                        }

                        cursor -= _window.count;
                        if (showVirtualAiTypingBubble && cursor == 0) {
                          return MessageBubble(
                            msg: ChatMessage(
                              text: '',
                              isUser: false,
                              modelName: chatProvider.selectedModel,
                            ),
                            showTypingIndicator: true,
                            searchQuery: searchQuery,
                            isCurrentSearchMessage: false,
                          );
                        }

                        return _buildWindowBanner(
                          key: const Key('load_newer_messages_banner'),
                          theme: themeProvider,
                          icon: Icons.keyboard_arrow_down,
                          label:
                              '${_window.newerCount(messages.length)} newer messages below',
                          onTap: () => _loadNewer(messages.length),
                          actionLabel: 'Latest',
                          onActionTap: scrollToBottom,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWindowBanner({
    required Key key,
    required ThemeProvider theme,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Center(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.containerFillColor.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: theme.subtitleColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(color: theme.subtitleColor, fontSize: 12),
                  ),
                ),
                if (actionLabel != null && onActionTap != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: onActionTap,
                    child: Text(
                      actionLabel,
                      style: TextStyle(
                        color: theme.markdownLinkColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Returns true when typing indicator should be shown:
  /// Loading is active, animations are disabled, and no AI response text yet.
  bool _showTypingIndicator(
    ChatProvider chatProvider,
    VfxProvider vfxProvider,
  ) {
    if (!chatProvider.isLoading || vfxProvider.enableLoadingAnimation) {
      return false;
    }

    final messages = chatProvider.messages;
    if (messages.isEmpty) return true;

    final last = messages.last;

    // If last message is from user, API hasn't created AI message yet
    if (last.isUser) return true;

    // If AI message exists but is empty or only whitespace, show typing indicator
    // Hide as soon as any non-whitespace text arrives
    return last.text.trim().isEmpty;
  }
}
