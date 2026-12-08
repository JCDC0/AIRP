import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/scale_provider.dart';
import '../providers/theme_provider.dart';
import '../utils/text_diff.dart';

/// Shows what a compaction changed, old text against new.
///
/// When [requireDecision] is true, the dialog stays open until the user chooses
/// Apply (returns `true`) or Reject (returns `false` after confirming that API
/// costs for the run were already incurred).
Future<bool?> showCompactDiff(
  BuildContext context, {
  required String title,
  required String before,
  required String after,
  bool requireDecision = false,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: !requireDecision,
    builder: (_) => CompactDiffDialog(
      title: title,
      before: before,
      after: after,
      requireDecision: requireDecision,
    ),
  );
}

class CompactDiffDialog extends StatefulWidget {
  final String title;
  final String before;
  final String after;
  final bool requireDecision;

  const CompactDiffDialog({
    super.key,
    required this.title,
    required this.before,
    required this.after,
    this.requireDecision = false,
  });

  @override
  State<CompactDiffDialog> createState() => _CompactDiffDialogState();
}

class _CompactDiffDialogState extends State<CompactDiffDialog> {
  late final List<DiffLine> _lines = TextDiff.lines(
    widget.before,
    widget.after,
  );
  bool _changesOnly = true;

  static const Color _addColor = Colors.greenAccent;
  static const Color _removeColor = Colors.redAccent;
  static final RegExp _headingPattern = RegExp(r'^(#{1,6})\s+');

  static bool _isMeaningful(DiffLine line) => line.text.trim().isNotEmpty;

  static int _headingLevel(String text) {
    final match = _headingPattern.firstMatch(text.trimLeft());
    return match == null ? 0 : match.group(1)!.length;
  }

  int _count(DiffLineKind kind) =>
      _lines.where((l) => l.kind == kind && _isMeaningful(l)).length;

  static int _words(String text) => RegExp(r'\S+').allMatches(text).length;

  /// Lines to render for the current toggle state.
  ///
  /// When Changes only is on, emits only meaningful added, removed, and edited
  /// lines grouped under their enclosing section headings (never unchanged
  /// sections and never `···` placeholders). When off, returns the full diff.
  List<DiffLine> _visible() {
    if (!_changesOnly) return _lines;
    final out = <DiffLine>[];
    final pendingHeadings = <(int level, DiffLine line)>[];
    for (final line in _lines) {
      if (!_isMeaningful(line)) continue;
      final level = _headingLevel(line.text);
      if (line.kind == DiffLineKind.same) {
        if (level > 0) {
          while (pendingHeadings.isNotEmpty &&
              pendingHeadings.last.$1 >= level) {
            pendingHeadings.removeLast();
          }
          pendingHeadings.add((level, line));
        }
        continue;
      }
      if (level > 0) {
        while (pendingHeadings.isNotEmpty && pendingHeadings.last.$1 >= level) {
          pendingHeadings.removeLast();
        }
      }
      for (final h in pendingHeadings) {
        out.add(h.$2);
      }
      pendingHeadings.clear();
      out.add(line);
    }
    return out;
  }

  Future<void> _confirmReject(
    BuildContext context,
    ThemeProvider theme,
    double fs,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('compact_diff_reject_warning'),
        backgroundColor: theme.scaffoldBackgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: theme.borderColor),
        ),
        title: Text(
          'Reject compaction changes?',
          style: TextStyle(color: theme.textColor, fontSize: fs + 2),
        ),
        content: Text(
          'This ignores and discards the compaction result, leaving your '
          'current conversation unchanged. API token costs for this compaction '
          'run have already been incurred and cannot be refunded.',
          style: TextStyle(color: theme.subtitleColor, fontSize: fs - 1),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(fontSize: fs - 1)),
          ),
          FilledButton(
            key: const Key('compact_diff_confirm_reject'),
            style: FilledButton.styleFrom(backgroundColor: _removeColor),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Reject', style: TextStyle(fontSize: fs - 1)),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);
    final scale = Provider.of<ScaleProvider>(context);
    final fs = scale.systemFontSize;
    final visible = _visible();
    final added = _count(DiffLineKind.added);
    final changed = _count(DiffLineKind.changed);
    final removed = _count(DiffLineKind.removed);
    final nothingChanged = added + changed + removed == 0;
    final beforeWords = _words(widget.before);
    final afterWords = _words(widget.after);
    final heavyShrink =
        beforeWords >= 50 && afterWords < (beforeWords * 0.7).floor();

    final dialog = Dialog(
      key: const Key('compact_diff_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
      backgroundColor: theme.scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: TextStyle(
                color: theme.textColor,
                fontSize: fs + 4,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _chip('+$added added', _addColor, theme, fs),
                _chip('~$changed edited', Colors.amberAccent, theme, fs),
                _chip('-$removed removed', _removeColor, theme, fs),
                _chip(
                  '$beforeWords → $afterWords words',
                  theme.subtitleColor,
                  theme,
                  fs,
                ),
              ],
            ),
            if (heavyShrink)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Large reduction detected ($beforeWords to $afterWords '
                  'words). Review carefully before applying, or reject to keep '
                  'the original.',
                  style: TextStyle(color: _removeColor, fontSize: fs - 2),
                ),
              ),
            if (widget.before.trim().isNotEmpty &&
                changed + removed == 0 &&
                added > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Nothing already in the old text was revised or condensed; '
                  'this run only added to it.',
                  style: TextStyle(color: Colors.amberAccent, fontSize: fs - 2),
                ),
              ),
            Row(
              children: [
                Text(
                  'Changes only',
                  style: TextStyle(color: theme.textColor, fontSize: fs - 1),
                ),
                Switch(
                  key: const Key('compact_diff_changes_only'),
                  value: _changesOnly,
                  activeThumbColor: theme.textColor,
                  onChanged: (v) => setState(() => _changesOnly = v),
                ),
              ],
            ),
            Divider(color: theme.borderColor, height: 1),
            Expanded(
              child: nothingChanged
                  ? Center(
                      child: Text(
                        'No changes.',
                        style: TextStyle(color: theme.subtitleColor),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: visible.length,
                      itemBuilder: (_, i) => _line(visible[i], theme, fs),
                    ),
            ),
            if (widget.requireDecision)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: const Key('compact_diff_reject'),
                    onPressed: () => _confirmReject(context, theme, fs),
                    child: Text(
                      'Reject',
                      style: TextStyle(color: _removeColor, fontSize: fs),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('compact_diff_apply'),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text('Apply', style: TextStyle(fontSize: fs)),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Close', style: TextStyle(fontSize: fs)),
                ),
              ),
          ],
        ),
      ),
    );

    if (!widget.requireDecision) return dialog;
    return PopScope(canPop: false, child: dialog);
  }

  Widget _chip(String text, Color color, ThemeProvider theme, double fs) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: fs - 3),
      ),
    );
  }

  Widget _line(DiffLine line, ThemeProvider theme, double fs) {
    final base = TextStyle(
      color: theme.textColor,
      fontSize: fs - 1,
      height: 1.35,
    );
    if (line.text.trim().isEmpty) return const SizedBox(height: 6);

    final (Color? tint, String mark) = switch (line.kind) {
      DiffLineKind.added => (_addColor, '+ '),
      DiffLineKind.removed => (_removeColor, '- '),
      DiffLineKind.changed => (Colors.amberAccent, '~ '),
      DiffLineKind.same => (null, '  '),
    };

    TextStyle styleFor(DiffOp op) => switch (op) {
      DiffOp.same => base,
      DiffOp.added => base.copyWith(
        backgroundColor: _addColor.withValues(alpha: 0.28),
      ),
      DiffOp.removed => base.copyWith(
        backgroundColor: _removeColor.withValues(alpha: 0.28),
        decoration: TextDecoration.lineThrough,
        decorationColor: _removeColor,
      ),
    };

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: tint?.withValues(alpha: 0.08),
        border: tint == null
            ? null
            : Border(left: BorderSide(color: tint, width: 3)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: mark,
              style: base.copyWith(color: tint ?? theme.subtitleColor),
            ),
            for (final span in line.spans)
              TextSpan(
                text: span.text,
                style: line.kind == DiffLineKind.same
                    ? base.copyWith(color: theme.subtitleColor)
                    : styleFor(span.op),
              ),
          ],
        ),
      ),
    );
  }
}
