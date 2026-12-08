import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:airp/models/chat_models.dart';
import 'package:airp/services/session_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('corrupt top-level JSON backs up raw blob and blocks overwrite', () async {
    const rawCorrupt = '[{"id":"1","title":"Truncated...';
    SharedPreferences.setMockInitialValues({
      SessionService.sessionsKey: rawCorrupt,
    });

    final service = SessionService(onStateChanged: () {});
    await service.loadSessions();

    expect(service.loadFailed, isTrue);
    expect(service.savedSessions, isEmpty);
    expect(service.lastCorruptBackupKey, isNotNull);

    // An autosave triggered after a failed load must NOT wipe airp_sessions.
    await service.persistSessions();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SessionService.sessionsKey), rawCorrupt);
    expect(prefs.getString(service.lastCorruptBackupKey!), rawCorrupt);
  });

  test('one malformed session entry is skipped while healthy sessions load', () async {
    final good = ChatSessionData(
      id: '100',
      title: 'Healthy Chat',
      messages: [ChatMessage(text: 'Hello', isUser: true)],
      modelName: 'm',
      tokenCount: 10,
      systemInstruction: '',
    ).toJson();
    final mixedPayload = jsonEncode([good, 'not-a-session-object']);

    SharedPreferences.setMockInitialValues({
      SessionService.sessionsKey: mixedPayload,
    });

    final service = SessionService(onStateChanged: () {});
    await service.loadSessions();

    expect(service.loadFailed, isFalse);
    expect(service.savedSessions, hasLength(1));
    expect(service.savedSessions.single.title, 'Healthy Chat');
    expect(service.lastCorruptBackupKey, isNotNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(service.lastCorruptBackupKey!), mixedPayload);
  });

  test('all-corrupt list sets loadFailed and protects stored data', () async {
    final allBad = jsonEncode(['bad1', 42]);
    SharedPreferences.setMockInitialValues({
      SessionService.sessionsKey: allBad,
    });

    final service = SessionService(onStateChanged: () {});
    await service.loadSessions();

    expect(service.loadFailed, isTrue);
    await service.persistSessions();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SessionService.sessionsKey), allBad);
  });
}
