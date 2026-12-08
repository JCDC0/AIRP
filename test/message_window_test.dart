import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:airp/models/chat_models.dart';
import 'package:airp/providers/chat_provider.dart';
import 'package:airp/providers/scale_provider.dart';
import 'package:airp/providers/search_provider.dart';
import 'package:airp/providers/settings_provider.dart';
import 'package:airp/providers/theme_provider.dart';
import 'package:airp/providers/vfx_provider.dart';
import 'package:airp/utils/message_window.dart';
import 'package:airp/widgets/chat_messages_list.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => call.method == 'readAll' ? <String, String>{} : null,
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MessageWindow pure calculations', () {
    test('tail opens with last 10 blocks for long conversations', () {
      final w = MessageWindow.tail(40);
      expect(w.start, 30);
      expect(w.end, 40);
      expect(w.count, MessageWindow.initialCount);
      expect(w.hasOlder, isTrue);
      expect(w.olderCount, 30);
      expect(w.hasNewer(40), isFalse);
    });

    test('loadOlder expands 10 -> 15 first, then slides by 5 capped at 15', () {
      var w = MessageWindow.tail(40);
      final step1 = w.loadOlder(40)!;
      expect(step1.window, const MessageWindow(start: 25, end: 40));
      expect(step1.window.count, 15);
      expect(step1.anchorIndex, 30);
      expect(step1.window.contains(step1.anchorIndex), isTrue);

      final step2 = step1.window.loadOlder(40)!;
      expect(step2.window, const MessageWindow(start: 20, end: 35));
      expect(step2.window.count, MessageWindow.maxVisible);
      expect(step2.anchorIndex, 25);
      expect(step2.window.contains(step2.anchorIndex), isTrue);
      expect(step2.window.newerCount(40), 5);
    });

    test('loadNewer slides back down toward tail capped at 15', () {
      const w = MessageWindow(start: 10, end: 25);
      final next = w.loadNewer(40)!;
      expect(next.window, const MessageWindow(start: 15, end: 30));
      expect(next.window.count, MessageWindow.maxVisible);
      expect(next.anchorIndex, 24);
      expect(next.window.contains(next.anchorIndex), isTrue);
    });

    test('syncForTotal keeps tail attached and never exceeds maxVisible', () {
      const atTail = MessageWindow(start: 25, end: 40);
      final afterNew = atTail.syncForTotal(41, wasAtTail: true);
      expect(afterNew, const MessageWindow(start: 26, end: 41));
      expect(afterNew.count, MessageWindow.maxVisible);
    });

    test('around centers a window around a search hit', () {
      final w = MessageWindow.around(5, 40);
      expect(w.contains(5), isTrue);
      expect(w.count, MessageWindow.maxVisible);
    });
  });

  testWidgets(
    'ChatMessagesList mounts only last 10 blocks on load without hiding context',
    (tester) async {
      final listKey = GlobalKey<ChatMessagesListState>();
      final scrollController = ScrollController();
      final transformController = TransformationController();
      addTearDown(() {
        scrollController.dispose();
        transformController.dispose();
      });

      final settings = SettingsProvider();
      final chat = ChatProvider()..updateSettings(settings);
      final messages = [
        ChatMessage(text: 'Chronicle block', isUser: false, isChronicle: true),
        for (var i = 1; i <= 39; i++)
          ChatMessage(text: 'Block number $i', isUser: i.isOdd),
      ];
      chat.loadSession(
        ChatSessionData(
          id: '1760000000001',
          title: 'Long Story',
          messages: messages,
          modelName: 'm',
          tokenCount: 0,
          systemInstruction: '',
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<ChatProvider>.value(value: chat),
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (_) => VfxProvider()),
            ChangeNotifierProvider(create: (_) => ScaleProvider()),
            ChangeNotifierProvider(create: (_) => ChatSearchProvider()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ChatMessagesList(
                key: listKey,
                scrollController: scrollController,
                transformationController: transformController,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Full conversation stays intact in ChatProvider for outbound JSON.
      expect(chat.messages, hasLength(40));
      expect(ChatProvider.pinChronicle(chat.messages, 30), hasLength(11));

      // UI window holds only the trailing 10 blocks (30..40).
      expect(
        listKey.currentState!.visibleWindow,
        const MessageWindow(start: 30, end: 40),
      );

      // Tapping the older banner expands to 15 (25..40) and anchors on block 30.
      await tester.tap(find.byKey(const Key('load_older_messages_banner')));
      await tester.pumpAndSettle();
      expect(
        listKey.currentState!.visibleWindow,
        const MessageWindow(start: 25, end: 40),
      );

      // Wait past the scroll cooldown, scroll back up to the top banner, and
      // confirm sliding caps visible blocks at 15 (20..35).
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 260)),
      );
      scrollController.jumpTo(scrollController.position.minScrollExtent);
      await tester.pumpAndSettle();
      expect(
        listKey.currentState!.visibleWindow,
        const MessageWindow(start: 20, end: 35),
      );
      expect(listKey.currentState!.visibleWindow.count, 15);

      // scrollToBottom snaps straight back to the trailing 10 blocks.
      listKey.currentState!.scrollToBottom();
      await tester.pumpAndSettle();
      expect(
        listKey.currentState!.visibleWindow,
        const MessageWindow(start: 30, end: 40),
      );
    },
  );
}
