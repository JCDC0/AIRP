import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:airp/models/chat_models.dart';
import 'package:airp/providers/chat_provider.dart';
import 'package:airp/services/compaction_service.dart';
import 'package:airp/utils/constants.dart';

/// Guards the rule-driven compact system: the shared document the rules edit,
/// the rule list's persistence and legacy migration, and the extraction a
/// multi-conversation merge depends on.
///
/// These are the parts worth testing because they are pure. The request
/// plumbing around them is a thin wrapper over the existing tool-detection
/// path and is only exercisable against a live provider.
void main() {
  group('CompactDocument edits', () {
    test('replace creates a section then overwrites it', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Cast', content: 'Alice.');
      doc.applyEdit(heading: 'Cast', content: 'Alice and Bob.');

      expect(doc.sections.length, 1);
      expect(doc.sections.first.body, 'Alice and Bob.');
    });

    test('append extends what an earlier rule wrote', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Cast', content: 'Alice.');
      doc.applyEdit(
        heading: 'Cast',
        content: 'Bob.',
        mode: DocumentEditMode.append,
      );

      expect(doc.sections.first.body, 'Alice.\n\nBob.');
    });

    test(
      'headings match case-insensitively so rules do not fork a section',
      () {
        final doc = CompactDocument();
        doc.applyEdit(heading: 'Cast', content: 'Alice.');
        doc.applyEdit(heading: '  cast ', content: 'Bob.');

        expect(doc.sections.length, 1);
        expect(doc.sections.first.heading, 'Cast');
        expect(doc.sections.first.body, 'Bob.');
      },
    );

    test('remove deletes a section', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Cast', content: 'Alice.');
      doc.applyEdit(
        heading: 'Cast',
        content: '',
        mode: DocumentEditMode.remove,
      );

      expect(doc.sections, isEmpty);
    });

    test(
      'an empty heading is ignored rather than creating a blank section',
      () {
        final doc = CompactDocument();
        doc.applyEdit(heading: '   ', content: 'orphan');

        expect(doc.sections, isEmpty);
      },
    );
  });

  group('CompactDocument tool arguments', () {
    test('applies a well formed call', () {
      final doc = CompactDocument();
      final heading = doc.applyToolArguments(
        jsonEncode({'heading': 'Story So Far', 'content': 'It began.'}),
      );

      expect(heading, 'Story So Far');
      expect(doc.sections.first.body, 'It began.');
    });

    test('honours the mode field', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Threads', content: 'One.');
      doc.applyToolArguments(
        jsonEncode({'heading': 'Threads', 'content': 'Two.', 'mode': 'append'}),
      );

      expect(doc.sections.first.body, 'One.\n\nTwo.');
    });

    test('malformed JSON is skipped, not thrown', () {
      final doc = CompactDocument();

      expect(doc.applyToolArguments('{not json'), isNull);
      expect(doc.sections, isEmpty);
    });

    test('a missing heading is skipped', () {
      final doc = CompactDocument();

      expect(doc.applyToolArguments(jsonEncode({'content': 'x'})), isNull);
      expect(doc.sections, isEmpty);
    });

    test('a non-string content field does not throw', () {
      final doc = CompactDocument();
      final heading = doc.applyToolArguments(
        jsonEncode({'heading': 'Cast', 'content': 42}),
      );

      expect(heading, 'Cast');
      expect(doc.sections.first.body, '');
    });
  });

  group('CompactDocument round trip', () {
    test('render then parse preserves sections', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Story So Far', content: 'It began.');
      doc.applyEdit(heading: 'Cast', content: 'Alice.');

      final reparsed = CompactDocument.parse(doc.render());

      expect(reparsed.sections.map((s) => s.heading), ['Story So Far', 'Cast']);
      expect(reparsed.sections.last.body, 'Alice.');
    });

    test('text with no headings is kept, not dropped', () {
      final doc = CompactDocument.parse('just some prose with no heading');

      expect(doc.sections.length, 1);
      expect(doc.sections.first.body, 'just some prose with no heading');
    });

    test('empty sections are not rendered', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Cast', content: '   ');

      expect(doc.render(), '');
      expect(doc.isEmpty, isTrue);
    });
  });

  group('rule persistence', () {
    test('encode then decode round-trips a rule list', () {
      final rules = [
        CompactRule(id: 'a', name: 'One', prompt: 'p1'),
        CompactRule(id: 'b', name: 'Two', prompt: 'p2', enabled: false),
      ];

      final decoded = CompactionService.decodeRules(
        CompactionService.encodeRules(rules),
      );

      expect(decoded, isNotNull);
      expect(decoded!.length, 2);
      expect(decoded[1].enabled, isFalse);
      expect(decoded[1].prompt, 'p2');
    });

    test('decode returns null for nothing stored, so migration can run', () {
      expect(CompactionService.decodeRules(null), isNull);
      expect(CompactionService.decodeRules(''), isNull);
      expect(CompactionService.decodeRules('{not json'), isNull);
      expect(CompactionService.decodeRules('[]'), isNull);
    });

    test('duplicate and empty ids are replaced', () {
      // Two rules sharing an id would share one text controller in the drawer,
      // so edits would land in the wrong prompt.
      final decoded = CompactionService.decodeRules(
        jsonEncode([
          {'id': 'same', 'name': 'A', 'prompt': 'a'},
          {'id': 'same', 'name': 'B', 'prompt': 'b'},
          {'name': 'C', 'prompt': 'c'},
        ]),
      );

      expect(decoded!.map((r) => r.id).toSet().length, 3);
    });

    test('legacy migration carries the user edited prompts across', () {
      final rules = CompactionService.migrateLegacyRules(
        compressPrompt: 'MINE A',
        voiceSamplesPrompt: 'MINE B',
        summaryName: 'S',
        voicesName: 'V',
      );

      expect(rules.map((r) => r.prompt), ['MINE A', 'MINE B']);
      expect(rules.map((r) => r.id).toSet().length, 2);
    });
  });

  group('merge extraction', () {
    ChatSessionData session(String title, List<ChatMessage> messages) =>
        ChatSessionData(
          id: title,
          title: title,
          messages: messages,
          modelName: 'm',
          tokenCount: 0,
          systemInstruction: '',
        );

    test('recognises a chronicle block by its flag', () {
      final s = session('A', [
        ChatMessage(text: 'body', isUser: false, isChronicle: true),
      ]);

      expect(ChatProvider.sessionHasCompactBlock(s), isTrue);
      expect(ChatProvider.extractCompactBlocks(s), 'body');
    });

    test('recognises an old summary block by its decorated heading', () {
      // Conversations compacted before isChronicle existed must still merge.
      final s = session('A', [
        ChatMessage(text: '**[Summary]**\n\nIt began.', isUser: false),
      ]);

      expect(ChatProvider.sessionHasCompactBlock(s), isTrue);
      expect(ChatProvider.extractCompactBlocks(s), 'It began.');
    });

    test('joins several blocks from one conversation', () {
      final s = session('A', [
        ChatMessage(text: '**[Summary]**\n\nOne.', isUser: false),
        ChatMessage(text: '**[Voice Samples]**\n\nTwo.', isUser: false),
      ]);

      expect(ChatProvider.extractCompactBlocks(s), 'One.\n\nTwo.');
    });

    test('a plain conversation has nothing to extract', () {
      final s = session('A', [
        ChatMessage(text: 'hello', isUser: true),
        ChatMessage(text: 'hi', isUser: false),
      ]);

      expect(ChatProvider.sessionHasCompactBlock(s), isFalse);
      expect(ChatProvider.extractCompactBlocks(s), isNull);
    });

    test('a user message that merely looks like a block is not extracted', () {
      final s = session('A', [
        ChatMessage(text: '**[Summary]**\n\nnot mine', isUser: true),
      ]);

      expect(ChatProvider.sessionHasCompactBlock(s), isFalse);
    });

    test('transcript skips the chronicle so it is not re-summarised', () {
      final s = session('A', [
        ChatMessage(text: 'standing doc', isUser: false, isChronicle: true),
        ChatMessage(text: 'hello', isUser: true),
        ChatMessage(text: 'hi', isUser: false),
      ]);

      final transcript = ChatProvider.transcriptOfSession(s);

      expect(transcript.contains('standing doc'), isFalse);
      expect(transcript.contains('User: hello'), isTrue);
      expect(transcript.contains('Assistant: hi'), isTrue);
    });

    test('merge prompt labels each source in order', () {
      final prompt = CompactionService.buildMergePrompt(
        instruction: SummarizeDefaults.defaultMergePrompt,
        extracts: [
          (title: 'First', body: 'one'),
          (title: 'Second', body: 'two'),
        ],
      );

      expect(
        prompt.indexOf('SOURCE 1: First') < prompt.indexOf('SOURCE 2: Second'),
        isTrue,
      );
    });
  });

  group('rule prompt assembly', () {
    test('tells the first rule the document is empty', () {
      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'One', prompt: 'do it'),
        document: CompactDocument(),
        transcript: 'User: hi',
      );

      expect(prompt.contains('empty, you are the first rule'), isTrue);
      expect(prompt.contains('do it'), isTrue);
      expect(prompt.contains('User: hi'), isTrue);
    });

    test('hands a later rule the document so it can revise it', () {
      final doc = CompactDocument();
      doc.applyEdit(heading: 'Cast', content: 'Alice.');

      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'b', name: 'Two', prompt: 'revise'),
        document: doc,
        transcript: 'User: hi',
      );

      expect(prompt.contains('## Cast'), isTrue);
      expect(prompt.contains('Alice.'), isTrue);
    });

    test('a nameless rule still gets a usable fallback heading', () {
      expect(
        CompactionService.fallbackHeadingFor(
          CompactRule(id: 'a', name: '  ', prompt: 'p'),
        ),
        'Summary',
      );
    });
  });

  group('rule prompts share a cacheable prefix', () {
    test('two rules in one run open with the same transcript block', () {
      const transcript = 'User: hi. Assistant: hello.';

      final first = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'Key Events', prompt: 'chronology'),
        document: CompactDocument(),
        transcript: transcript,
      );
      final doc = CompactDocument()
        ..applyEdit(heading: 'Key Events', content: 'Day 1.');
      final second = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'b', name: 'Cast', prompt: 'characters'),
        document: doc,
        transcript: transcript,
      );

      // Automatic provider caching matches from the start of the message, so
      // the transcript has to lead or every rule is billed for another copy.
      final prefix = CompactionService.cacheablePrefix(transcript);
      expect(first.startsWith(prefix), isTrue);
      expect(second.startsWith(prefix), isTrue);
    });

    test('the rule instruction comes after the transcript', () {
      const transcript = 'User: hi.';
      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'Key Events', prompt: 'chronology'),
        document: CompactDocument(),
        transcript: transcript,
      );

      expect(
        prompt.indexOf('YOUR INSTRUCTION'),
        greaterThan(prompt.indexOf(transcript)),
      );
    });
  });

  group('chronicle mode preserves history and separates from simple mode', () {
    test('chronicle mode uses reviseNotice and preservation guidance', () {
      final doc = CompactDocument()
        ..applyEdit(heading: 'Key Events', content: 'Day 1. Arrived.');

      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'Key Events', prompt: 'chronology'),
        document: doc,
        transcript: 'User: hi.',
        asChronicle: true,
      );

      expect(prompt.contains(CompactionService.reviseNotice), isTrue);
      expect(prompt, contains('Your section "Key Events" already exists'));
      expect(prompt, contains('mode "patch"'));
      expect(
        CompactionService.systemInstructionFor(asChronicle: true),
        CompactionService.chronicleSystemInstruction,
      );
      expect(
        CompactionService.systemInstructionFor(asChronicle: false),
        CompactionService.systemInstruction,
      );
    });

    test('simple mode gets simpleContextNotice instead of chronicle notice', () {
      final doc = CompactDocument()
        ..applyEdit(heading: 'Key Events', content: 'Day 1.');

      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'b', name: 'Cast', prompt: 'characters'),
        document: doc,
        transcript: 'User: hi.',
        asChronicle: false,
      );

      expect(prompt.contains(CompactionService.reviseNotice), isFalse);
      expect(prompt.contains(CompactionService.simpleContextNotice), isTrue);
    });

    test('reviseNotice is absent for the first rule of a fresh document', () {
      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'Key Events', prompt: 'chronology'),
        document: CompactDocument(),
        transcript: 'User: hi.',
        asChronicle: true,
      );

      expect(prompt.contains(CompactionService.reviseNotice), isFalse);
      expect(prompt.contains('empty, you are the first rule'), isTrue);
    });

    test('the notice sits between the document and the rule instruction', () {
      final doc = CompactDocument()
        ..applyEdit(heading: 'Key Events', content: 'Day 1.');

      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(id: 'a', name: 'Key Events', prompt: 'chronology'),
        document: doc,
        transcript: 'User: hi.',
        asChronicle: true,
      );

      expect(
        prompt.indexOf(CompactionService.reviseNotice),
        greaterThan(prompt.indexOf('DOCUMENT SO FAR')),
      );
      expect(
        prompt.indexOf(CompactionService.reviseNotice),
        lessThan(prompt.indexOf('YOUR INSTRUCTION')),
      );
    });

    test('strips legacy trailing CONVERSATION TRANSCRIPT header from rule', () {
      final prompt = CompactionService.buildRulePrompt(
        rule: CompactRule(
          id: 'a',
          name: 'Story So Far',
          prompt: SummarizeDefaults.defaultCompressPrompt,
        ),
        document: CompactDocument(),
        transcript: 'User: hi.',
        asChronicle: true,
      );

      expect(prompt.endsWith('CONVERSATION TRANSCRIPT:'), isFalse);
      expect(prompt, startsWith(CompactionService.cacheablePrefix('User: hi.')));
    });
  });

  group('patch mode applies targeted edits and keeps untouched history', () {
    test('patches exact substring and appends new entries in one call', () {
      final doc = CompactDocument.parse(
        '## Key Events\n\n'
        '- Day 1: Schiwi arrives at the docks.\n'
        '- Day 2: The shard is locked.\n'
        '- Day 3: Old Man Wu warns about the syndicate.',
      );

      final touched = doc.applyToolArguments(
        jsonEncode({
          'heading': 'Key Events',
          'mode': 'patch',
          'edits': [
            {
              'find': '- Day 2: The shard is locked.',
              'replace': '- Day 2: The shard was unlocked at the clinic.',
            },
          ],
          'content': '- Day 4: They depart for the safehouse.',
        }),
        ownHeading: 'Key Events',
      );

      expect(touched, 'Key Events');
      final body = doc.sections.single.body;
      expect(body, contains('- Day 1: Schiwi arrives at the docks.'));
      expect(body, contains('- Day 2: The shard was unlocked at the clinic.'));
      expect(body, contains('- Day 3: Old Man Wu warns about the syndicate.'));
      expect(body, contains('- Day 4: They depart for the safehouse.'));
      expect(body, isNot(contains('is locked')));
    });

    test('falls back to trimmed-line matching when indentation differs', () {
      final doc = CompactDocument.parse(
        '## Open Threads\n\n'
        '- Find the courier\n'
        '- Decrypt the black shard',
      );

      doc.applyPatch(
        heading: 'Open Threads',
        edits: const [
          DocumentPatchEdit(find: '  - Find the courier  ', replace: ''),
        ],
      );

      expect(doc.sections.single.body, '- Decrypt the black shard');
    });

    test('no-op patch preserves the existing section unchanged', () {
      final doc = CompactDocument.parse('## Cast\n\n### Wu\nFixer.');
      final touched = doc.applyToolArguments(
        jsonEncode({'heading': 'Cast', 'mode': 'patch', 'edits': []}),
        ownHeading: 'Cast',
      );

      expect(touched, 'Cast');
      expect(doc.sections.single.body, '### Wu\nFixer.');
    });

    test('patch on a missing section creates it from content and demotes headings', () {
      final doc = CompactDocument();
      doc.applyToolArguments(
        jsonEncode({
          'heading': 'Cast',
          'mode': 'patch',
          'content': '## Wu\nFixer.',
        }),
        ownHeading: 'Cast',
      );

      expect(doc.sections, hasLength(1));
      expect(doc.sections.single.body, '### Wu\nFixer.');
    });

    test('tool specs expose patch mode and edits schema', () {
      final openAi = CompactionService.buildToolSpec();
      final props =
          (openAi['function'] as Map)['parameters']['properties'] as Map;
      expect((props['mode'] as Map)['enum'], contains('patch'));
      expect(props.containsKey('edits'), isTrue);

      final gemini = CompactionService.buildGeminiFunctionDeclarations().single;
      final geminiProps = (gemini['parameters'] as Map)['properties'] as Map;
      expect(geminiProps.containsKey('edits'), isTrue);

      final locked = CompactionService.buildToolSpec(incrementalOnly: true);
      final lockedMode =
          ((locked['function'] as Map)['parameters']['properties']['mode']
              as Map)['enum'];
      expect(lockedMode, ['patch', 'append']);
    });

    test('disallowReplace refuses to wipe out a long existing section', () {
      final doc = CompactDocument.parse(
        '## Key Events\n\n'
        'Day 1: Long established history covering twenty words of important '
        'details and multiple ongoing story arcs that must survive.',
      );

      doc.applyToolArguments(
        jsonEncode({
          'heading': 'Key Events',
          'mode': 'replace',
          'content': 'Day 2: Only recent chat.',
        }),
        ownHeading: 'Key Events',
        disallowReplace: true,
      );

      expect(doc.sections.single.body, contains('Day 1: Long established'));
      expect(doc.sections.single.body, contains('Day 2: Only recent chat.'));
    });

    test('adoptMatchingSections maps merged chronicle headings in-place', () {
      final doc = CompactDocument.parse(
        '## Story So Far\n\nArc 1.\n\n'
        '## Cast\n\nHero.\n\n'
        '## Relationships\n\nAllies.\n\n'
        '## World and Setting\n\nAcademy.\n\n'
        '## Open Threads\n\nMystery.\n\n'
        '## Unrelated Scratch\n\nOld note.',
      );
      final rules = [
        CompactRule(id: '1', name: 'Key Events', prompt: 'p'),
        CompactRule(id: '2', name: 'Characters', prompt: 'p'),
        CompactRule(id: '3', name: 'Relationships and Dynamics', prompt: 'p'),
        CompactRule(id: '4', name: 'Established Lore', prompt: 'p'),
        CompactRule(id: '5', name: 'Unresolved Threads', prompt: 'p'),
        CompactRule(id: '6', name: 'Cast and Voices', prompt: 'p'),
      ];

      final adopted = CompactionService.adoptMatchingSections(doc, rules);

      expect(adopted, {
        'Story So Far': 'Key Events',
        'Cast': 'Characters',
        'Relationships': 'Relationships and Dynamics',
        'World and Setting': 'Established Lore',
        'Open Threads': 'Unresolved Threads',
      });
      expect(doc.hasSection('Key Events'), isTrue);
      expect(
        doc.sections.firstWhere((s) => s.heading == 'Key Events').body,
        'Arc 1.',
      );
      expect(
        doc.sections.firstWhere((s) => s.heading == 'Characters').body,
        'Hero.',
      );
      expect(CompactionService.leftoverSections(doc, rules), [
        'Unrelated Scratch',
      ]);
    });
  });

  // A chronicle run parses the standing chronicle back into sections and each
  // rule replaces its own. Two things made that read as an append instead.
  group('a seeded chronicle is revised in place, not appended to', () {
    test('sub-headings inside a section survive a render and parse', () {
      final doc = CompactDocument()
        ..applyEdit(
          heading: 'Cast and Voices',
          content: '### Schiwi\n- "Hold it."\n\n### Wu\n- "Pay first."',
        );
      final reparsed = CompactDocument.parse(doc.render());
      expect(reparsed.sections.map((s) => s.heading), ['Cast and Voices']);
    });

    test('a ## per character in the content cannot split the section', () {
      final doc = CompactDocument()
        ..applyEdit(
          heading: 'Cast and Voices',
          content: '## Schiwi\n- "Hold it."\n\n## Wu\n- "Pay first."',
        );
      final reparsed = CompactDocument.parse(doc.render());
      expect(reparsed.sections, hasLength(1));

      // The next run's replace then leaves nothing of the old cast behind.
      reparsed.applyToolArguments(
        jsonEncode({
          'heading': 'Cast and Voices',
          'content': '### Schiwi\n- "New line."',
          'mode': 'replace',
        }),
        ownHeading: 'Cast and Voices',
      );
      expect(reparsed.render(), isNot(contains('Pay first')));
    });

    test('a content line repeating its own heading is dropped', () {
      final doc = CompactDocument()
        ..applyEdit(heading: 'Key Events', content: '## Key Events\nDay 1.');
      expect(doc.sections.single.body, 'Day 1.');
    });

    test('a drifted heading is filed under the rule\'s own section', () {
      final doc = CompactDocument.parse(
        '## Relationships and Dynamics\nOld pairing notes.',
      );
      final touched = doc.applyToolArguments(
        jsonEncode({
          'heading': 'Relationships & Dynamics',
          'content': 'Merged notes.',
          'mode': 'replace',
        }),
        ownHeading: 'Relationships and Dynamics',
      );
      expect(touched, 'Relationships and Dynamics');
      expect(doc.sections, hasLength(1));
      expect(doc.sections.single.body, 'Merged notes.');
    });

    test('an exact match to another rule\'s section still edits it', () {
      final doc = CompactDocument.parse(
        '## Key Events\nA.\n\n## Characters\nB.',
      );
      doc.applyToolArguments(
        jsonEncode({'heading': 'Key Events', 'content': 'A, revised.'}),
        ownHeading: 'Characters',
      );
      expect(doc.sections.map((s) => s.body), ['A, revised.', 'B.']);
    });
  });

  // A chronicle made by a merge carries headings no rule owns ("Story So
  // Far"), so every rule wrote its own section beside them and the story
  // was told twice.
  group('leftover sections are folded in, then retired', () {
    CompactRule rule(String name, {bool enabled = true}) =>
        CompactRule(id: name, name: name, prompt: 'p', enabled: enabled);

    test('sections no rule owns are leftovers; a disabled rule still owns', () {
      final doc = CompactDocument.parse(
        '## Story So Far\nDay 1.\n\n## Key Events\nA.\n\n'
        '## Characters\nWu.\n\n## Cast\n',
      );
      expect(
        CompactionService.leftoverSections(doc, [
          rule('Key Events'),
          rule('Characters', enabled: false),
        ]),
        ['Story So Far'],
        reason: 'an empty Cast has nothing to fold and is not listed',
      );
    });

    test('every rule is told what is going and where to fold it', () {
      final prompt = CompactionService.buildRulePrompt(
        rule: rule('Key Events'),
        document: CompactDocument.parse('## Story So Far\nDay 1.'),
        transcript: 'T',
        leftovers: ['Story So Far'],
      );
      expect(prompt, contains('LEFTOVER SECTIONS: "Story So Far"'));
      expect(prompt, contains('"Key Events"'));
      expect(prompt, startsWith(CompactionService.cacheablePrefix('T')));
    });

    test("a write aimed at a leftover lands in the rule's own section", () {
      final doc = CompactDocument.parse('## Story So Far\nDay 1.');
      final touched = doc.applyToolArguments(
        jsonEncode({'heading': 'Story So Far', 'content': 'Day 1. Day 2.'}),
        ownHeading: 'Key Events',
        retiring: ['Story So Far'],
      );
      expect(touched, 'Key Events');
      expect(
        doc.sections.firstWhere((s) => s.heading == 'Story So Far').body,
        'Day 1.',
      );
    });

    test("removing a missing heading never deletes the rule's own section", () {
      final doc = CompactDocument.parse('## Key Events\nA.');
      doc.applyToolArguments(
        jsonEncode({'heading': 'Old Notes', 'content': '', 'mode': 'remove'}),
        ownHeading: 'Key Events',
      );
      expect(doc.hasSection('Key Events'), isTrue);
    });
  });
}
