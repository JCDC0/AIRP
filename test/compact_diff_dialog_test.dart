import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:airp/providers/scale_provider.dart';
import 'package:airp/providers/theme_provider.dart';
import 'package:airp/widgets/compact_diff_dialog.dart';

/// The review popup after a compaction. Its job is to make an append-only
/// chronicle run obvious, so that is what these check.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(
    WidgetTester tester,
    String before,
    String after, {
    bool requireDecision = false,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => ScaleProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CompactDiffDialog(
              title: 'Chronicle changes',
              before: before,
              after: after,
              requireDecision: requireDecision,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('an append-only run is called out', (tester) async {
    await show(
      tester,
      '## Key Events\n\n- Day 1.',
      '## Key Events\n\n- Day 1.\n- Day 2.',
    );
    expect(find.text('+1 added'), findsOneWidget);
    expect(find.text('~0 edited'), findsOneWidget);
    expect(find.textContaining('only added to it'), findsOneWidget);
  });

  testWidgets('a revising run is not called an append', (tester) async {
    await show(
      tester,
      '## Key Events\n\n- Day 1: they meet at the bar.',
      '## Key Events\n\n- Day 1: they meet at the club.\n- Day 2.',
    );
    expect(find.text('~1 edited'), findsOneWidget);
    expect(find.textContaining('only added to it'), findsNothing);
  });

  testWidgets(
    'Changes only shows only changed/removed/added lines with no ellipses, and off shows full content',
    (tester) async {
      const before =
          '## Unchanged Section\n\n'
          '- Untouched plot line.\n\n'
          '## Key Events\n\n'
          '- Day 1: kept intact.\n'
          '- Day 2: Schiwi visited the old clinic.\n'
          '- Wu vanished from the docks.';
      const after =
          '## Unchanged Section\n\n'
          '- Untouched plot line.\n\n'
          '## Key Events\n\n'
          '- Day 1: kept intact.\n'
          '- Day 2: Schiwi visited the new clinic.\n'
          '- Reina unlocked the safehouse.';

      await show(tester, before, after);

      expect(find.text('···'), findsNothing);
      expect(find.textContaining('Unchanged Section', findRichText: true), findsNothing);
      expect(find.textContaining('Untouched plot line.', findRichText: true), findsNothing);
      expect(find.textContaining('Day 1: kept intact.', findRichText: true), findsNothing);
      expect(find.textContaining('Key Events', findRichText: true), findsOneWidget);
      expect(find.textContaining('Schiwi visited the', findRichText: true), findsOneWidget);
      expect(find.textContaining('Wu vanished from the docks.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Reina unlocked the safehouse.', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(const Key('compact_diff_changes_only')));
      await tester.pumpAndSettle();

      expect(find.text('···'), findsNothing);
      expect(find.textContaining('Unchanged Section', findRichText: true), findsOneWidget);
      expect(find.textContaining('Untouched plot line.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Day 1: kept intact.', findRichText: true), findsOneWidget);
    },
  );

  testWidgets('a large chronicle shrinkage shows a reduction warning', (tester) async {
    final before = '## Story So Far\n\n${List.filled(60, 'history').join(' ')}';
    const after = '## Story So Far\n\nShort rewrite.';
    await show(tester, before, after);
    expect(find.textContaining('Large reduction detected'), findsOneWidget);
  });

  testWidgets('requireDecision Reject warns about incurred costs and returns false on confirm', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    bool? decision;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => ScaleProvider()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  decision = await showCompactDiff(
                    context,
                    title: 'Chronicle changes',
                    before: '## Key Events\n\n- Day 1.',
                    after: '## Key Events\n\n- Day 2.',
                    requireDecision: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('compact_diff_apply')), findsOneWidget);
    expect(find.byKey(const Key('compact_diff_reject')), findsOneWidget);

    await tester.tap(find.byKey(const Key('compact_diff_reject')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('compact_diff_reject_warning')), findsOneWidget);
    expect(find.textContaining('already been incurred'), findsOneWidget);

    await tester.tap(find.byKey(const Key('compact_diff_confirm_reject')));
    await tester.pumpAndSettle();

    expect(decision, isFalse);
  });

  testWidgets('requireDecision Apply returns true', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    bool? decision;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => ScaleProvider()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  decision = await showCompactDiff(
                    context,
                    title: 'Chronicle changes',
                    before: '## Key Events\n\n- Day 1.',
                    after: '## Key Events\n\n- Day 2.',
                    requireDecision: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('compact_diff_apply')));
    await tester.pumpAndSettle();

    expect(decision, isTrue);
  });
}
