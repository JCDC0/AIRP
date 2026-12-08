import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:airp/models/chat_models.dart';
import 'package:airp/providers/chat_provider.dart';
import 'package:airp/providers/settings_provider.dart';
import 'package:airp/services/chat_api_service.dart';
import 'package:airp/services/compaction_service.dart';

/// Drives whole compaction runs through [ChatProvider.compactWithRules] with
/// the network replaced, covering what the unit tests on [CompactDocument]
/// cannot: that Stop ends a run without branching, and that a seeded
/// chronicle run revises the old section and records both versions for the
/// review popup.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ChatProvider chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    chat = ChatProvider()..updateSettings(SettingsProvider());
    await Future<void>.delayed(Duration.zero);
  });

  ChatSessionData session(List<ChatMessage> messages) => ChatSessionData(
    id: '100',
    title: 'Story',
    messages: messages,
    modelName: 'm',
    tokenCount: 0,
    systemInstruction: '',
  );

  final rule = CompactRule(
    id: 'r1',
    name: 'Relationships and Dynamics',
    prompt: 'Track who stands where with whom.',
  );

  ToolDetectionResult edit(String heading, String content) =>
      ToolDetectionResult(
        type: 'tool_call',
        toolName: CompactionService.toolName,
        toolArguments: jsonEncode({
          'heading': heading,
          'content': content,
          'mode': 'replace',
        }),
      );

  test('Stop in the chat input ends a run and changes nothing', () async {
    chat.loadSession(
      session([
        ChatMessage(text: 'We meet Wu.', isUser: true),
        ChatMessage(text: 'Wu names his price.', isUser: false),
      ]),
    );
    final pending = Completer<ToolDetectionResult?>();
    chat.oneShotDetectOverride = (_) => pending.future;

    final run = chat.compactWithRules(rules: [rule], asChronicle: true);
    await Future<void>.delayed(Duration.zero);
    expect(chat.isCompacting, isTrue);
    expect(chat.isLoading, isTrue, reason: 'the input shows Stop, not Send');

    chat.cancelGeneration();

    expect(await run, ChatProvider.compactStoppedNotice);
    expect(chat.isCompacting, isFalse);
    expect(chat.currentSessionId, '100', reason: 'no branch was made');
    expect(chat.messages, hasLength(2));
    expect(chat.takePointAtChronicle(), isFalse);
  });

  test(
    'a seeded run revises the old section under a drifted heading',
    () async {
      chat.loadSession(
        session([
          ChatMessage(
            text:
                '**[Chronicle]**\n\n## Relationships and Dynamics\n\n'
                'Schiwi distrusts Wu.',
            isUser: false,
            isChronicle: true,
          ),
          ChatMessage(text: 'Wu saves Schiwi.', isUser: true),
          ChatMessage(text: 'Schiwi thanks him.', isUser: false),
        ]),
      );
      chat.oneShotDetectOverride = (_) async =>
          edit('Relationships & Dynamics', 'Schiwi has come to trust Wu.');

      expect(
        await chat.compactWithRules(
          rules: [rule],
          asChronicle: true,
          blockCount: 0,
        ),
        isNull,
      );

      expect(
        chat.lastCompactBefore,
        '## Relationships and Dynamics\n\nSchiwi distrusts Wu.',
      );
      expect(
        chat.lastCompactAfter,
        '## Relationships and Dynamics\n\nSchiwi has come to trust Wu.',
      );
      expect(chat.currentChronicle!.text, isNot(contains('distrusts')));

      // The new conversation opens pointing at its chronicle, once.
      expect(chat.takePointAtChronicle(), isTrue);
      expect(chat.takePointAtChronicle(), isFalse);
    },
  );

  test("a merged chronicle's standard sections are adopted in-place without losing history", () async {
    chat.loadSession(
      session([
        ChatMessage(
          text:
              '**[Chronicle]**\n\n## Story So Far\n\nDay 1: they meet.\n\n'
              '## Characters\n\nWu, a fixer.',
          isUser: false,
          isChronicle: true,
        ),
        ChatMessage(text: 'Day 2.', isUser: true),
        ChatMessage(text: 'They strike a deal.', isUser: false),
      ]),
    );
    final prompts = <String>[];
    chat.oneShotDetectOverride = (prompt) async {
      prompts.add(prompt);
      return ToolDetectionResult(
        type: 'tool_call',
        toolName: CompactionService.toolName,
        toolArguments: jsonEncode({
          'heading': 'Key Events',
          'mode': 'patch',
          'edits': [],
          'content': 'Day 2: a deal.',
        }),
      );
    };

    await chat.compactWithRules(
      rules: [
        CompactRule(id: 'k', name: 'Key Events', prompt: 'Chronology.'),
        CompactRule(
          id: 'c',
          name: 'Characters',
          prompt: 'Cast.',
          enabled: false,
        ),
      ],
      asChronicle: true,
      blockCount: 0,
    );

    expect(prompts.single, isNot(contains('LEFTOVER SECTIONS')));
    expect(prompts.single, contains('locked to incremental updates'));
    expect(
      chat.lastCompactAfter,
      '## Key Events\n\nDay 1: they meet.\n\nDay 2: a deal.\n\n'
      '## Characters\n\nWu, a fixer.',
      reason: 'Story So Far was adopted as Key Events preserving Day 1 intact',
    );
  });

  test("unrecognized leftover sections are folded in and retired", () async {
    chat.loadSession(
      session([
        ChatMessage(
          text:
              '**[Chronicle]**\n\n## Legacy Scratchpad\n\nDay 1: they meet.\n\n'
              '## Characters\n\nWu, a fixer.',
          isUser: false,
          isChronicle: true,
        ),
        ChatMessage(text: 'Day 2.', isUser: true),
        ChatMessage(text: 'They strike a deal.', isUser: false),
      ]),
    );
    final prompts = <String>[];
    chat.oneShotDetectOverride = (prompt) async {
      prompts.add(prompt);
      return edit('Key Events', 'Day 1: they meet. Day 2: a deal.');
    };

    await chat.compactWithRules(
      rules: [
        CompactRule(id: 'k', name: 'Key Events', prompt: 'Chronology.'),
        CompactRule(
          id: 'c',
          name: 'Characters',
          prompt: 'Cast.',
          enabled: false,
        ),
      ],
      asChronicle: true,
      blockCount: 0,
    );

    expect(prompts.single, contains('LEFTOVER SECTIONS: "Legacy Scratchpad"'));
    expect(
      chat.lastCompactAfter,
      '## Characters\n\nWu, a fixer.\n\n'
      '## Key Events\n\nDay 1: they meet. Day 2: a deal.',
      reason: 'unrecognized leftovers still fold and retire while disabled rules stay',
    );
  });

  test('patch mode updates a chronicle section without losing prior lines', () async {
    chat.loadSession(
      session([
        ChatMessage(
          text:
              '**[Chronicle]**\n\n## Relationships and Dynamics\n\n'
              '- Arc 1: Schiwi met Reina in the undercity.\n'
              '- Arc 2: Schiwi distrusts Wu.',
          isUser: false,
          isChronicle: true,
        ),
        ChatMessage(text: 'Wu saves Schiwi.', isUser: true),
        ChatMessage(text: 'Schiwi thanks him.', isUser: false),
      ]),
    );
    final prompts = <String>[];
    chat.oneShotDetectOverride = (prompt) async {
      prompts.add(prompt);
      return ToolDetectionResult(
        type: 'tool_call',
        toolName: CompactionService.toolName,
        toolArguments: jsonEncode({
          'heading': 'Relationships and Dynamics',
          'mode': 'patch',
          'edits': [
            {
              'find': '- Arc 2: Schiwi distrusts Wu.',
              'replace': '- Arc 2: Schiwi came to trust Wu after he saved her.',
            },
          ],
          'content': '- Arc 3: They agreed to work together.',
        }),
      );
    };

    expect(
      await chat.compactWithRules(
        rules: [rule],
        asChronicle: true,
        blockCount: 0,
      ),
      isNull,
    );

    expect(prompts.single, contains(CompactionService.reviseNotice));
    expect(
      chat.lastCompactAfter,
      contains('- Arc 1: Schiwi met Reina in the undercity.'),
    );
    expect(
      chat.lastCompactAfter,
      contains('- Arc 2: Schiwi came to trust Wu after he saved her.'),
    );
    expect(
      chat.lastCompactAfter,
      contains('- Arc 3: They agreed to work together.'),
    );
  });

  test('deferCommit stages changes so rejecting leaves the conversation untouched', () async {
    chat.loadSession(
      session([
        ChatMessage(
          text:
              '**[Chronicle]**\n\n## Relationships and Dynamics\n\n'
              'Schiwi distrusts Wu.',
          isUser: false,
          isChronicle: true,
        ),
        ChatMessage(text: 'Wu saves Schiwi.', isUser: true),
        ChatMessage(text: 'Schiwi thanks him.', isUser: false),
      ]),
    );
    chat.oneShotDetectOverride = (_) async =>
        edit('Relationships and Dynamics', 'Rewritten badly.');

    expect(
      await chat.compactWithRules(
        rules: [rule],
        asChronicle: true,
        blockCount: 0,
        deferCommit: true,
      ),
      isNull,
    );

    expect(chat.hasPendingCompaction, isTrue);
    expect(chat.currentSessionId, '100', reason: 'not branched before accept');
    expect(chat.takePointAtChronicle(), isFalse);
    expect(chat.lastCompactAfter, contains('Rewritten badly.'));

    chat.discardPendingCompaction();
    expect(chat.hasPendingCompaction, isFalse);
    expect(chat.currentSessionId, '100');
    expect(chat.currentChronicle!.text, contains('Schiwi distrusts Wu.'));
    expect(chat.messages, hasLength(3));
  });

  test('deferCommit followed by commitPendingCompaction branches and points at chronicle', () async {
    chat.loadSession(
      session([
        ChatMessage(
          text:
              '**[Chronicle]**\n\n## Relationships and Dynamics\n\n'
              'Schiwi distrusts Wu.',
          isUser: false,
          isChronicle: true,
        ),
        ChatMessage(text: 'Wu saves Schiwi.', isUser: true),
        ChatMessage(text: 'Schiwi thanks him.', isUser: false),
      ]),
    );
    chat.oneShotDetectOverride = (_) async =>
        edit('Relationships and Dynamics', 'Schiwi trusts Wu.');

    expect(
      await chat.compactWithRules(
        rules: [rule],
        asChronicle: true,
        blockCount: 0,
        deferCommit: true,
      ),
      isNull,
    );

    expect(await chat.commitPendingCompaction(), isTrue);
    expect(chat.hasPendingCompaction, isFalse);
    expect(chat.currentSessionId, isNot('100'));
    expect(chat.currentChronicle!.text, contains('Schiwi trusts Wu.'));
    expect(chat.takePointAtChronicle(), isTrue);
  });
}
