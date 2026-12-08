import 'dart:convert';

/// One user-defined step of the original compact system.
///
/// The compact system used to be exactly two hardcoded prompts (summary, voice
/// samples) whose outputs became two separate chat messages. It is now an
/// ordered list of rules whose outputs are edits against ONE shared document,
/// so the result is a single block that the rules compose rather than
/// concatenate.
class CompactRule {
  /// Stable id, used to key the drawer's per-rule text controllers.
  final String id;

  /// Short label shown in the drawer and in the progress readout.
  String name;

  /// The instruction sent to the model for this rule.
  String prompt;

  /// Disabled rules are skipped without being deleted.
  bool enabled;

  CompactRule({
    required this.id,
    required this.name,
    required this.prompt,
    this.enabled = true,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'prompt': prompt,
    'enabled': enabled,
  };

  factory CompactRule.fromJson(Map<String, dynamic> json) => CompactRule(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Rule',
    prompt: json['prompt'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
  );

  CompactRule copyWith({String? name, String? prompt, bool? enabled}) =>
      CompactRule(
        id: id,
        name: name ?? this.name,
        prompt: prompt ?? this.prompt,
        enabled: enabled ?? this.enabled,
      );
}

/// How a rule's tool call changes the shared document.
enum DocumentEditMode {
  /// Create the section, or overwrite its body if it exists.
  replace,

  /// Apply targeted find/replace tweaks and optionally append new material.
  patch,

  /// Add to the end of an existing section's body, creating it if absent.
  append,

  /// Delete the section.
  remove,
}

/// One targeted find/replace edit inside an existing section body.
class DocumentPatchEdit {
  final String find;
  final String replace;

  const DocumentPatchEdit({required this.find, required this.replace});
}

DocumentEditMode _modeFromName(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'patch':
      return DocumentEditMode.patch;
    case 'append':
      return DocumentEditMode.append;
    case 'remove':
    case 'delete':
      return DocumentEditMode.remove;
    default:
      return DocumentEditMode.replace;
  }
}

/// One heading plus its body.
class DocumentSection {
  final String heading;
  final String body;

  const DocumentSection({required this.heading, required this.body});
}

/// The shared document the compact rules edit.
///
/// Sectioned rather than a flat string so a later rule can revise what an
/// earlier one wrote instead of only appending to it, and so the document
/// round-trips through markdown: an existing summary or chronicle block can be
/// parsed back in and edited further on the next compaction.
class CompactDocument {
  final List<DocumentSection> sections;

  CompactDocument({List<DocumentSection>? sections})
    : sections = sections ?? <DocumentSection>[];

  bool get isEmpty => sections.every((s) => s.body.trim().isEmpty);

  /// Applies one edit, matching an existing section by case-insensitive,
  /// trimmed heading so the model does not create "Cast" and "cast" as two
  /// sections across rules.
  void applyEdit({
    required String heading,
    required String content,
    DocumentEditMode mode = DocumentEditMode.replace,
  }) {
    final key = heading.trim();
    if (key.isEmpty) return;
    final index = sections.indexWhere(
      (s) => s.heading.trim().toLowerCase() == key.toLowerCase(),
    );

    if (mode == DocumentEditMode.remove) {
      if (index >= 0) sections.removeAt(index);
      return;
    }

    final clean = _cleanContent(key, content);
    if (index < 0) {
      sections.add(DocumentSection(heading: key, body: clean));
      return;
    }

    final existing = sections[index];
    final body = mode == DocumentEditMode.append
        ? '${existing.body.trimRight()}\n\n$clean'.trim()
        : clean;
    sections[index] = DocumentSection(heading: existing.heading, body: body);
  }

  /// Applies targeted [edits] and an optional [appendContent] to [heading]
  /// while leaving untouched text in the section intact.
  ///
  /// Each edit matches exact substring first, then falls back to contiguous
  /// trimmed-line matching and collapsed-whitespace line matching so minor
  /// spacing differences do not drop a valid tweak. Unmatched edits are
  /// skipped rather than risking duplication or corruption.
  void applyPatch({
    required String heading,
    List<DocumentPatchEdit> edits = const [],
    String appendContent = '',
  }) {
    final key = heading.trim();
    if (key.isEmpty) return;

    final index = sections.indexWhere(
      (s) => s.heading.trim().toLowerCase() == key.toLowerCase(),
    );
    final cleanAppend = appendContent.trim().isEmpty
        ? ''
        : _cleanContent(key, appendContent);

    if (index < 0) {
      final seed = cleanAppend.isNotEmpty
          ? cleanAppend
          : edits
                .map((e) => e.replace.trim())
                .where((s) => s.isNotEmpty)
                .join('\n\n');
      if (seed.isEmpty) return;
      sections.add(
        DocumentSection(heading: key, body: _cleanContent(key, seed)),
      );
      return;
    }

    final existing = sections[index];
    var body = existing.body.replaceAll('\r\n', '\n');
    for (final edit in edits) {
      final find = edit.find.replaceAll('\r\n', '\n');
      if (find.trim().isEmpty) continue;
      final replacement = edit.replace.replaceAll('\r\n', '\n');
      body = _replaceOnce(body, find, replacement);
    }

    body = body.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (cleanAppend.isNotEmpty) {
      body = body.isEmpty ? cleanAppend : '$body\n\n$cleanAppend';
    }
    final cleaned = body.isEmpty ? '' : _cleanContent(existing.heading, body);
    sections[index] = DocumentSection(heading: existing.heading, body: cleaned);
  }

  static String _replaceOnce(String body, String find, String replacement) {
    final exactIndex = body.indexOf(find);
    if (exactIndex >= 0) {
      return body.replaceRange(exactIndex, exactIndex + find.length, replacement);
    }

    final bodyLines = body.split('\n');
    final findLines = find.trim().split('\n');
    if (findLines.isEmpty || findLines.length > bodyLines.length) return body;

    String normalize(String line, {required bool collapseSpaces}) {
      final trimmed = line.trim();
      return collapseSpaces
          ? trimmed.replaceAll(RegExp(r'[ \t]+'), ' ')
          : trimmed;
    }

    for (final collapseSpaces in const [false, true]) {
      final target = [
        for (final l in findLines) normalize(l, collapseSpaces: collapseSpaces),
      ];
      for (var i = 0; i <= bodyLines.length - target.length; i++) {
        var matched = true;
        for (var j = 0; j < target.length; j++) {
          if (normalize(bodyLines[i + j], collapseSpaces: collapseSpaces) !=
              target[j]) {
            matched = false;
            break;
          }
        }
        if (matched) {
          final before = bodyLines.sublist(0, i);
          final after = bodyLines.sublist(i + target.length);
          final next = <String>[
            ...before,
            if (replacement.isNotEmpty) ...replacement.split('\n'),
            ...after,
          ];
          return next.join('\n');
        }
      }
    }
    return body;
  }

  /// Whether [heading] names a section already in the document.
  bool hasSection(String heading) {
    final key = heading.trim().toLowerCase();
    return sections.any((s) => s.heading.trim().toLowerCase() == key);
  }

  /// Keeps a section body from breaking the document's structure.
  ///
  /// [CompactDocument.parse] splits on `#` and `##` lines, so a body carrying
  /// its own `## Name` per character came back on the next run as separate
  /// top-level sections. The rule's replace then overwrote only the stub, and
  /// the old character blocks survived beside the new ones, so the chronicle
  /// read as appended to. Those lines are demoted to `###`, and a leading line
  /// that only repeats the section's own heading is dropped.
  static String _cleanContent(String heading, String content) {
    final lines = content.trim().split('\n');
    final own = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(lines.first.trim());
    if (own != null &&
        own.group(1)!.trim().toLowerCase() == heading.trim().toLowerCase()) {
      lines.removeAt(0);
    }
    return lines
        .map(
          (l) => l.replaceFirstMapped(
            RegExp(r'^(\s*)#{1,2}(\s+)'),
            (m) => '${m[1]}###${m[2]}',
          ),
        )
        .join('\n')
        .trim();
  }

  /// Applies a raw tool-call argument blob.
  ///
  /// Returns the heading touched, or null when the payload was unusable. The
  /// model controls this JSON, so every field is treated as untrusted and a
  /// malformed blob is skipped rather than thrown.
  ///
  /// [ownHeading] is the section the calling rule owns. A heading that
  /// matches no existing section is filed there instead of opening a new one:
  /// a model writing "Relationships & Dynamics" against an existing
  /// "Relationships and Dynamics" otherwise added a second section holding
  /// only the new material while the old one rode along untouched, which is
  /// appending under another name. An exact match still edits that section,
  /// so a rule can revise another rule's work.
  ///
  /// [retiring] are leftover sections the run deletes at the end. A write
  /// aimed at one goes to [ownHeading] too, or it would be deleted with it.
  ///
  /// A remove is never redirected: removing a heading that does not exist
  /// would otherwise delete the rule's own section.
  String? applyToolArguments(
    String rawJson, {
    String? ownHeading,
    Iterable<String> retiring = const [],
    bool disallowReplace = false,
  }) {
    Map<String, dynamic> args;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      args = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    final heading = args['heading'];
    final content = args['content'];
    if (heading is! String || heading.trim().isEmpty) return null;
    final mode = _modeFromName(args['mode'] as String?);
    final own = ownHeading?.trim() ?? '';
    final key = heading.trim().toLowerCase();
    final retiringHit = retiring.any((r) => r.trim().toLowerCase() == key);
    final target =
        (mode != DocumentEditMode.remove &&
            own.isNotEmpty &&
            (!hasSection(heading) || retiringHit))
        ? own
        : heading.trim();
    final parsedEdits = _parsePatchEdits(args['edits']);
    final textContent = content is String ? content : '';

    if (mode == DocumentEditMode.patch) {
      applyPatch(
        heading: target,
        edits: parsedEdits,
        appendContent: textContent,
      );
      return target;
    }

    // Safety guard for existing chronicle sections: even if a provider ignores
    // the incremental-only schema enum and sends replace/remove, refuse to wipe
    // out an existing section.
    if (disallowReplace && hasSection(target)) {
      if (mode == DocumentEditMode.remove) {
        return target;
      }
      if (mode == DocumentEditMode.replace) {
        if (parsedEdits.isNotEmpty) {
          applyPatch(
            heading: target,
            edits: parsedEdits,
            appendContent: textContent,
          );
          return target;
        }
        final existing = sections.firstWhere(
          (s) => s.heading.trim().toLowerCase() == target.toLowerCase(),
        );
        final existingWords = _wordCount(existing.body);
        final incomingWords = _wordCount(textContent);
        if (textContent.trim().isEmpty) {
          return target;
        }
        if (existingWords > 0 && incomingWords < (existingWords * 0.75).floor()) {
          applyEdit(
            heading: target,
            content: textContent,
            mode: DocumentEditMode.append,
          );
          return target;
        }
      }
    }

    applyEdit(heading: target, content: textContent, mode: mode);
    return target;
  }

  static int _wordCount(String text) => RegExp(r'\S+').allMatches(text).length;

  static List<DocumentPatchEdit> _parsePatchEdits(dynamic raw) {
    if (raw is! List) return const [];
    final out = <DocumentPatchEdit>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final find = map['find'] ?? map['old_text'] ?? map['old'];
      final replace = map['replace'] ?? map['new_text'] ?? map['new'] ?? '';
      if (find is! String || find.trim().isEmpty) continue;
      out.add(
        DocumentPatchEdit(
          find: find,
          replace: replace is String ? replace : '',
        ),
      );
    }
    return out;
  }

  /// Renders to markdown. Headings are `##` so they paint through the
  /// markdown structure colour, which the Summarize drawer's own output
  /// already relies on.
  String render() {
    final buf = StringBuffer();
    for (final s in sections) {
      if (s.body.trim().isEmpty) continue;
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln('## ${s.heading}');
      buf.writeln();
      buf.writeln(s.body.trim());
    }
    return buf.toString().trimRight();
  }

  /// Parses markdown produced by [render], and degrades sensibly on anything
  /// else: text before the first heading becomes an untitled leading section
  /// so no content is silently dropped.
  factory CompactDocument.parse(String text) {
    final doc = CompactDocument();
    final lines = text.split('\n');
    String? heading;
    final body = <String>[];

    void flush() {
      final joined = body.join('\n').trim();
      body.clear();
      final current = heading;
      if (current == null) {
        if (joined.isNotEmpty) {
          doc.sections.add(DocumentSection(heading: 'Summary', body: joined));
        }
        return;
      }
      doc.sections.add(DocumentSection(heading: current, body: joined));
    }

    for (final line in lines) {
      // Only the levels render() writes start a section; a ### belongs to the
      // section it sits in.
      final match = RegExp(r'^#{1,2}\s+(.*)$').firstMatch(line.trimLeft());
      if (match != null) {
        flush();
        heading = match.group(1)!.trim();
        continue;
      }
      body.add(line);
    }
    flush();
    return doc;
  }
}

/// Prompt assembly and tool specs for the rule-driven compact system.
class CompactionService {
  CompactionService._();

  static const String toolName = 'edit_document';

  static const String _toolDescription =
      'Edit the shared compaction document. Call this exactly once for the '
      'section you are responsible for. Modes: "patch" (preferred when '
      'updating an existing chronicle section: apply targeted find/replace '
      'tweaks in "edits" and optionally append new material in "content", '
      'leaving untouched history intact), "replace" (write a new section or '
      'rewrite one when restructuring), "append" (add new material to the end '
      'of an existing section), and "remove" (delete an obsolete section). '
      'Write markdown prose without repeating the section heading inside '
      'content.';

  static const String systemInstruction =
      'You maintain a single shared reference document that summarises a '
      'roleplay conversation. You are given the conversation transcript, the '
      'document built so far in this run, and one instruction describing the '
      'section you are responsible for. Call the edit_document tool exactly '
      'once for your section. Record only what the transcript establishes; '
      'invent nothing. Do not repeat sections another rule already wrote.';

  static const String chronicleSystemInstruction =
      'You maintain a cumulative, long-term chronicle across multiple roleplay '
      'conversations. You are given the latest conversation transcript, the '
      'standing chronicle document so far, and one instruction describing the '
      'section you are responsible for. Call the edit_document tool exactly '
      'once.\n'
      'PRESERVATION RULES:\n'
      '- DOCUMENT SO FAR is the canonical record of all prior conversations. '
      'The transcript above is ONLY the latest conversation to integrate into '
      'it, not a replacement for the story so far.\n'
      '- Preserve established facts, plot lines, arcs, character details, '
      'relationships, lore, and open threads from your existing section unless '
      'the new transcript explicitly resolves, updates, or contradicts them.\n'
      '- Do NOT rewrite the chronicle from scratch, drop earlier plot lines, '
      'or replace the core of the chronicle with only the recent '
      'conversation.\n'
      '- When your section already exists in DOCUMENT SO FAR, prefer mode '
      '"patch": use "edits" (find/replace) for targeted updates, status '
      'changes, or cleaning up redundancy, and "content" to append new '
      'developments from the transcript. If nothing in your section changed, '
      'call "patch" with empty edits and empty content.\n'
      '- Use mode "replace" only when creating your section for the first '
      'time, folding in leftover sections, or when a structural reorganization '
      'is genuinely needed, and still keep all established history and details '
      'intact.\n'
      '- Any word-count or length target in your rule instruction applies only '
      'to the NEW material added from this conversation, never as a cap that '
      'forces deleting prior chronicle history.\n'
      '- Record only what the existing chronicle and the transcript establish; '
      'invent nothing. Do not restate sections another rule owns.';

  /// Selects the system instruction for simple compaction or chronicle mode.
  static String systemInstructionFor({required bool asChronicle}) =>
      asChronicle ? chronicleSystemInstruction : systemInstruction;

  /// Shown in Chronicle mode whenever the standing document is not empty.
  ///
  /// Guides the model to preserve prior chronicle history, make targeted
  /// tweaks via patch, and fold in new developments proportionally rather than
  /// rewriting the whole chronicle around the newest conversation.
  static const String reviseNotice =
      'CHRONICLE UPDATE: DOCUMENT SO FAR above is the canonical long-term '
      'chronicle from earlier conversations, and CONVERSATION TRANSCRIPT above '
      'is only the latest conversation to fold into it. Preserve existing '
      'plot lines, character details, and established history; do not rewrite '
      'the whole section or replace earlier history with only the recent '
      'conversation. Prefer mode "patch" with targeted find/replace edits to '
      'tweak or clean existing entries plus optional "content" to add new '
      'developments. Treat any word limit in your rule instruction as a guide '
      'for the new additions only, not a reason to cut prior chronicle '
      'history.';

  /// Shown in Simple mode whenever earlier rules already populated the
  /// shared document in the current run.
  static const String simpleContextNotice =
      'DOCUMENT SO FAR above holds sections written by earlier rules for this '
      'same conversation. Write your own section without repeating what they '
      'already cover.';

  /// Sections in a seeded document that no rule owns.
  ///
  /// A chronicle made by a merge, or under rules since renamed, carries its
  /// own headings ("Story So Far", "Cast"). No rule ever replaced those, so
  /// every rule wrote its own section beside them and the chronicle told the
  /// story twice. Every rule in the list counts as an owner, enabled or not,
  /// so switching a rule off for one run does not delete its section.
  static List<String> leftoverSections(
    CompactDocument document,
    Iterable<CompactRule> rules,
  ) {
    final owned = rules.map((r) => fallbackHeadingFor(r).toLowerCase()).toSet();
    return [
      for (final s in document.sections)
        if (!owned.contains(s.heading.trim().toLowerCase()) &&
            s.body.trim().isNotEmpty)
          s.heading.trim(),
    ];
  }

  /// Tells a rule which sections are going away, so it carries what belongs
  /// to it across before they are deleted at the end of the run.
  static String leftoverNotice(
    List<String> leftovers, {
    required String ownHeading,
  }) =>
      'LEFTOVER SECTIONS: ${leftovers.map((h) => '"$h"').join(', ')} '
      'belong to no rule. They are left over from an earlier format and are '
      'deleted when this run ends. Fold anything in them that belongs in your '
      'section, "$ownHeading", into it now, preserving important details so '
      'nothing that matters is lost. Do not edit or recreate the leftover '
      'sections themselves.';

  static const String _incrementalToolDescription =
      'Update your existing chronicle section without rewriting it from '
      'scratch. Use mode "patch" to apply targeted find/replace tweaks in '
      '"edits" and optionally append new developments in "content", or mode '
      '"append" to add new developments at the end. Untouched chronicle '
      'history stays intact automatically. Write markdown prose without '
      'repeating the section heading inside content.';

  /// Canonical heading groups used to adopt seeded sections from merged or
  /// renamed chronicles into matching user rules in-place without lossy
  /// LLM rewrites. Earlier entries in each list take precedence when multiple
  /// rules match the same group.
  static const List<List<String>> _headingSynonymGroups = [
    [
      'key events',
      'story so far',
      'summary',
      'events',
      'timeline',
      'chronology',
      'plot',
      'plot summary',
      'story',
    ],
    [
      'characters',
      'cast',
      'character profiles',
      'character bios',
      'character roster',
      'npcs',
      'cast and voices',
    ],
    [
      'relationships and dynamics',
      'relationships',
      'dynamics',
      'bonds',
    ],
    [
      'established lore',
      'world and setting',
      'worldbuilding',
      'world building',
      'lore',
      'world',
      'setting',
    ],
    [
      'unresolved threads',
      'open threads',
      'active threads',
      'plot threads',
      'threads',
      'hooks',
      'mysteries',
    ],
  ];

  static const Set<String> _headingStopWords = {
    'and',
    'the',
    'of',
    'in',
    'for',
    'to',
    'so',
    'far',
    'a',
    'an',
  };

  /// Adopts seeded sections whose headings come from a merge or older rule
  /// names (such as "Story So Far" -> "Key Events", "World and Setting" ->
  /// "Established Lore") by renaming them in-place to the matching unclaimed
  /// rule's heading.
  ///
  /// Preserves 100% of the prior section body verbatim so the rule can apply
  /// incremental `patch` edits instead of rewriting thousands of words from
  /// scratch and losing history. Returns a map of old heading to adopted rule
  /// heading.
  static Map<String, String> adoptMatchingSections(
    CompactDocument document,
    Iterable<CompactRule> rules,
  ) {
    final ruleHeadings = <String>[];
    final seenRuleKeys = <String>{};
    for (final r in rules) {
      final h = fallbackHeadingFor(r);
      final k = h.toLowerCase();
      if (seenRuleKeys.add(k)) {
        ruleHeadings.add(h);
      }
    }

    final claimedRuleKeys = <String>{
      for (final s in document.sections)
        if (seenRuleKeys.contains(s.heading.trim().toLowerCase()))
          s.heading.trim().toLowerCase(),
    };

    final adopted = <String, String>{};
    for (var i = 0; i < document.sections.length; i++) {
      final section = document.sections[i];
      final oldHeading = section.heading.trim();
      final oldKey = oldHeading.toLowerCase();
      if (seenRuleKeys.contains(oldKey) || section.body.trim().isEmpty) {
        continue;
      }

      final match = _matchUnclaimedRuleHeading(
        oldKey,
        ruleHeadings,
        claimedRuleKeys,
      );
      if (match == null) continue;

      document.sections[i] = DocumentSection(
        heading: match,
        body: section.body,
      );
      claimedRuleKeys.add(match.toLowerCase());
      adopted[oldHeading] = match;
    }
    return adopted;
  }

  static String? _matchUnclaimedRuleHeading(
    String sectionKey,
    List<String> ruleHeadings,
    Set<String> claimedRuleKeys,
  ) {
    final unclaimed = [
      for (final h in ruleHeadings)
        if (!claimedRuleKeys.contains(h.toLowerCase())) h,
    ];
    if (unclaimed.isEmpty) return null;

    // 1. Canonical synonym group match, preferring the highest-priority entry
    // in the group (for example "Cast" prefers "Characters" over "Cast and
    // Voices" when both rules exist).
    for (final group in _headingSynonymGroups) {
      if (!group.contains(sectionKey)) continue;
      String? best;
      var bestRank = group.length;
      for (final candidate in unclaimed) {
        final rank = group.indexOf(candidate.toLowerCase());
        if (rank >= 0 && rank < bestRank) {
          bestRank = rank;
          best = candidate;
        }
      }
      if (best != null) return best;
    }

    // 2. Significant-word overlap fallback when exactly one unclaimed rule
    // shares a meaningful word with the seeded heading.
    Set<String> tokens(String s) => RegExp(r'[a-z0-9]+')
        .allMatches(s.toLowerCase())
        .map((m) => m[0]!)
        .where((t) => t.length >= 3 && !_headingStopWords.contains(t))
        .toSet();

    final sectionTokens = tokens(sectionKey);
    if (sectionTokens.isEmpty) return null;

    final matches = <String>[];
    for (final candidate in unclaimed) {
      if (sectionTokens.intersection(tokens(candidate)).isNotEmpty) {
        matches.add(candidate);
      }
    }
    return matches.length == 1 ? matches.single : null;
  }

  /// OpenAI-compatible tool spec.
  ///
  /// When [incrementalOnly] is true (updating an existing chronicle section),
  /// restricts `mode` to `patch` and `append` so the model cannot rewrite or
  /// wipe out prior chronicle history from scratch.
  static Map<String, dynamic> buildToolSpec({bool incrementalOnly = false}) => {
    'type': 'function',
    'function': {
      'name': toolName,
      'description': incrementalOnly
          ? _incrementalToolDescription
          : _toolDescription,
      'parameters': {
        'type': 'object',
        'properties': {
          'heading': {
            'type': 'string',
            'description':
                'The section heading to write, for example "Story So Far", '
                '"Cast", "Relationships" or "Open Threads". Reuse an existing '
                'heading exactly when updating it.',
          },
          'mode': {
            'type': 'string',
            'enum': incrementalOnly
                ? ['patch', 'append']
                : ['patch', 'replace', 'append', 'remove'],
            'description': incrementalOnly
                ? 'patch to apply targeted find/replace edits and optionally '
                      'append new entries, or append to add new entries at '
                      'the end of the existing section.'
                : 'patch to apply targeted edits and optionally append new '
                      'entries (preferred when updating an existing chronicle '
                      'section), replace to write or rewrite a section, append '
                      'to add to the end, remove to delete it.',
          },
          'edits': {
            'type': 'array',
            'description':
                'Used with mode "patch": targeted find/replace tweaks against '
                'existing text in the section. Use an empty replace string to '
                'remove a specific obsolete line.',
            'items': {
              'type': 'object',
              'properties': {
                'find': {
                  'type': 'string',
                  'description':
                      'Exact existing passage or line(s) in the section to '
                      'update.',
                },
                'replace': {
                  'type': 'string',
                  'description':
                      'Updated text to put in its place (empty string to '
                      'delete it).',
                },
              },
              'required': ['find', 'replace'],
            },
          },
          'content': {
            'type': 'string',
            'description': incrementalOnly
                ? 'Only NEW markdown prose from the latest transcript to '
                      'append at the end of the section (optional in patch '
                      'mode). Do NOT copy existing untouched history here, '
                      'and do not include the heading itself.'
                : 'Section body as markdown prose for replace/append, or '
                      'optional new material to append after applying edits in '
                      'patch mode. Do not include the heading itself.',
          },
        },
        'required': ['heading'],
      },
    },
  };

  /// Gemini function declaration. Same tool, uppercase schema types and no
  /// `function` wrapper, matching the split the web search tool already makes.
  static List<Map<String, dynamic>> buildGeminiFunctionDeclarations({
    bool incrementalOnly = false,
  }) => [
    {
      'name': toolName,
      'description': incrementalOnly
          ? _incrementalToolDescription
          : _toolDescription,
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'heading': {
            'type': 'STRING',
            'description':
                'The section heading to write, for example "Story So Far", '
                '"Cast", "Relationships" or "Open Threads". Reuse an existing '
                'heading exactly when updating it.',
          },
          'mode': {
            'type': 'STRING',
            'description': incrementalOnly
                ? 'One of patch or append. patch applies targeted find/replace '
                      'edits and optionally appends new entries; append adds '
                      'new entries to the end of the existing section.'
                : 'One of patch, replace, append or remove. patch applies '
                      'targeted edits and optionally appends new entries '
                      '(preferred when updating an existing chronicle '
                      'section), replace writes or rewrites the section, '
                      'append extends it, remove deletes it.',
          },
          'edits': {
            'type': 'ARRAY',
            'description':
                'Used with mode "patch": targeted find/replace tweaks against '
                'existing text in the section. Use an empty replace string to '
                'remove a specific obsolete line.',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'find': {
                  'type': 'STRING',
                  'description':
                      'Exact existing passage or line(s) in the section to '
                      'update.',
                },
                'replace': {
                  'type': 'STRING',
                  'description':
                      'Updated text to put in its place (empty string to '
                      'delete it).',
                },
              },
              'required': ['find', 'replace'],
            },
          },
          'content': {
            'type': 'STRING',
            'description': incrementalOnly
                ? 'Only NEW markdown prose from the latest transcript to '
                      'append at the end of the section (optional in patch '
                      'mode). Do NOT copy existing untouched history here, '
                      'and do not include the heading itself.'
                : 'Section body as markdown prose for replace/append, or '
                      'optional new material to append after applying edits in '
                      'patch mode. Do not include the heading itself.',
          },
        },
        'required': ['heading'],
      },
    },
  ];

  static final RegExp _trailingTranscriptHeader = RegExp(
    r'\s*CONVERSATION TRANSCRIPT:\s*$',
    caseSensitive: false,
  );

  /// The per-rule prompt: the transcript, the document so far, then the rule's
  /// own instruction.
  ///
  /// That order is deliberate and load bearing. The transcript is identical for
  /// every rule in a run and dwarfs everything else, so putting it first makes
  /// it a prefix the provider's automatic caching can reuse across all of a
  /// run's calls. Leading with the instruction, as this did, moves the first
  /// difference to within a few characters of the start, so nothing after it
  /// can ever be a cache hit and every rule is billed for another full copy of
  /// the transcript.
  ///
  /// The document follows the transcript rather than preceding it because it
  /// changes with every rule. It is included at all so a rule can revise
  /// earlier rules' work, which is the point of editing one document instead of
  /// concatenating separate answers.
  static String buildRulePrompt({
    required CompactRule rule,
    required CompactDocument document,
    required String transcript,
    List<String> leftovers = const [],
    bool asChronicle = false,
  }) {
    final ownHeading = fallbackHeadingFor(rule);
    final buf = StringBuffer();
    buf.writeln('CONVERSATION TRANSCRIPT:');
    buf.writeln(transcript);
    buf.writeln();
    if (!document.isEmpty) {
      buf.writeln('DOCUMENT SO FAR:');
      buf.writeln(document.render());
      buf.writeln();
      if (asChronicle) {
        buf.writeln(reviseNotice);
        if (document.hasSection(ownHeading)) {
          buf.writeln(
            'Your section "$ownHeading" already exists above and is locked to '
            'incremental updates (mode "patch" or "append"). Do NOT re-output '
            'untouched existing entries: put only targeted fixes/updates in '
            '"edits" and only NEW developments from the latest transcript in '
            '"content". If nothing in "$ownHeading" changed, call mode '
            '"patch" with empty edits and empty content.',
          );
        } else {
          buf.writeln(
            'Your section "$ownHeading" does not exist yet. Create it with '
            'mode "replace" using the transcript above'
            '${leftovers.isEmpty ? '.' : ' and any relevant leftover sections.'}',
          );
        }
      } else {
        buf.writeln(simpleContextNotice);
      }
      buf.writeln();
      if (leftovers.isNotEmpty) {
        buf.writeln(leftoverNotice(leftovers, ownHeading: ownHeading));
        buf.writeln();
      }
    } else {
      buf.writeln('DOCUMENT SO FAR: (empty, you are the first rule)');
      buf.writeln();
    }
    final cleanedPrompt = rule.prompt
        .replaceFirst(_trailingTranscriptHeader, '')
        .trim();
    buf.writeln('YOUR INSTRUCTION (rule "${rule.name}"):');
    buf.writeln(cleanedPrompt);
    return buf.toString().trimRight();
  }

  /// The part of a rule prompt that is the same for every rule in one run.
  ///
  /// Exposed so a test can assert the property that makes caching possible
  /// rather than asserting the exact wording of the prompt.
  static String cacheablePrefix(String transcript) =>
      '''CONVERSATION TRANSCRIPT:
$transcript''';

  /// A model that answered with prose instead of calling the tool still did
  /// the work, so its text is filed under the rule's own name rather than
  /// discarded.
  static String fallbackHeadingFor(CompactRule rule) =>
      rule.name.trim().isEmpty ? 'Summary' : rule.name.trim();

  /// Builds the initial rule list from the legacy two prompts.
  ///
  /// Carries the user's own edited text across rather than resetting to the
  /// defaults: these two prompts have been editable and persisted since
  /// 0.7.x, so replacing them on upgrade would throw away real work.
  static List<CompactRule> migrateLegacyRules({
    required String compressPrompt,
    required String voiceSamplesPrompt,
    required String summaryName,
    required String voicesName,
  }) => [
    CompactRule(id: 'rule_0', name: summaryName, prompt: compressPrompt),
    CompactRule(id: 'rule_1', name: voicesName, prompt: voiceSamplesPrompt),
  ];

  /// Matches the decorated heading the compact system writes on its blocks,
  /// e.g. `**[Summary]**`, `**[Voice Samples]**`, `**[Chronicle]**`.
  static final RegExp blockHeadingPattern = RegExp(r'^\*\*\[([^\]]+)\]\*\*');

  /// True when [text] opens with one of those decorated headings.
  ///
  /// This is how a pre-existing compact block is recognised in an old
  /// conversation that predates the `isChronicle` flag, so conversations
  /// summarised by any earlier version are still mergeable.
  static bool looksLikeCompactBlock(String text) =>
      blockHeadingPattern.hasMatch(text.trimLeft());

  /// Strips a decorated heading off a block body.
  static String stripBlockHeading(String text) {
    final trimmed = text.trim();
    final match = RegExp(r'^\*\*\[[^\]]+\]\*\*\s*').firstMatch(trimmed);
    return match == null ? trimmed : trimmed.substring(match.end).trim();
  }

  /// Builds the final merge prompt for a multi-conversation chronicle.
  static String buildMergePrompt({
    required String instruction,
    required List<({String title, String body})> extracts,
  }) {
    final buf = StringBuffer();
    buf.writeln(instruction.trim());
    buf.writeln();
    for (var i = 0; i < extracts.length; i++) {
      buf.writeln('--- SOURCE ${i + 1}: ${extracts[i].title} ---');
      buf.writeln(extracts[i].body.trim());
      buf.writeln();
    }
    return buf.toString().trimRight();
  }

  /// Encodes [rules] for SharedPreferences.
  static String encodeRules(List<CompactRule> rules) =>
      jsonEncode(rules.map((r) => r.toJson()).toList());

  /// Decodes rules, returning null when nothing usable is stored so the caller
  /// can fall back to migrating the legacy two-prompt setup.
  static List<CompactRule>? decodeRules(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final rules = <CompactRule>[];
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        // The drawer keys a TextEditingController per rule id, so an id that
        // arrived empty or duplicated has to be replaced or two rules share
        // one controller and edits land in the wrong prompt.
        final existing = map['id'];
        final taken = rules.map((r) => r.id).toSet();
        if (existing is! String ||
            existing.isEmpty ||
            taken.contains(existing)) {
          map['id'] = 'rule_$i';
        }
        rules.add(CompactRule.fromJson(map));
      }
      return rules.isEmpty ? null : rules;
    } catch (_) {
      return null;
    }
  }
}
