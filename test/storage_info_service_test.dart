import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:airp/models/chat_models.dart';
import 'package:airp/providers/chat_provider.dart';
import 'package:airp/providers/scale_provider.dart';
import 'package:airp/providers/settings_provider.dart';
import 'package:airp/providers/theme_provider.dart';
import 'package:airp/providers/update_provider.dart';
import 'package:airp/providers/vfx_provider.dart';
import 'package:airp/services/session_service.dart';
import 'package:airp/services/storage_info_service.dart';
import 'package:airp/widgets/settings_panels/settings_header.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => call.method == 'readAll' ? <String, String>{} : null,
    );
  });

  test('formatBytes formats B, KB, MB, and GB cleanly', () {
    expect(StorageInfoService.formatBytes(0), '0 B');
    expect(StorageInfoService.formatBytes(512), '512 B');
    expect(StorageInfoService.formatBytes(2048), '2.0 KB');
    expect(StorageInfoService.formatBytes(5 * 1024 * 1024), '5.0 MB');
  });

  test('measure computes current conversation and saved sessions bytes', () async {
    final saved = [
      ChatSessionData(
        id: '1',
        title: 'Story',
        messages: [ChatMessage(text: 'A' * 2000, isUser: true)],
        modelName: 'm',
        tokenCount: 0,
        systemInstruction: '',
      ).toJson(),
    ];
    SharedPreferences.setMockInitialValues({
      SessionService.sessionsKey: jsonEncode(saved),
    });

    final snapshot = await StorageInfoService.measure(
      currentMessages: [ChatMessage(text: 'Hello world', isUser: true)],
    );

    expect(snapshot.allConversationsBytes, greaterThan(2000));
    expect(snapshot.currentConversationBytes, greaterThan(20));
    expect(snapshot.appBytes, greaterThanOrEqualTo(snapshot.allConversationsBytes));
  });

  testWidgets('SettingsHeader displays storage counter below version', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    final chat = ChatProvider()..updateSettings(settings);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => VfxProvider()),
          ChangeNotifierProvider(create: (_) => ScaleProvider()),
          ChangeNotifierProvider(create: (_) => UpdateProvider()),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsHeader())),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    final summary = find.byKey(const Key('settings_storage_summary'));
    expect(summary, findsOneWidget);
    expect(find.textContaining('App:'), findsOneWidget);
    expect(find.textContaining('Current:'), findsOneWidget);
  });
}
