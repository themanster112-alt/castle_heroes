import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/premium.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<RaceQuestion> realBank(String file) => [
  for (final row in jsonDecode(File('data/$file').readAsStringSync()) as List)
    RaceQuestion.fromJson(Map<String, dynamic>.from(row as Map)),
];

void main() {
  final children = realBank('children_questions.json');
  final adults = realBank('adults_questions.json');

  test('Fewer than three sections is not enough', () {
    expect(Sections.problem({'الجغرافيا', 'اللغة'}, [children]), isNotNull);
  });

  test('Three tiny sections run dry, big ones do not', () {
    expect(
      Sections.problem(
        {'الأمثال والحكم', 'ماركات وشركات', 'السيارات'},
        // The real small sections keep growing; a bank cut to 100 questions
        // stays too small whatever sections are chosen.
        [children.take(100).toList()],
      ),
      contains('الأسئلة قليلة'),
    );
    expect(
      Sections.problem(
        {'الجغرافيا', 'الدين والقرآن', 'العلوم'},
        [children, adults],
      ),
      isNull,
    );
  });

  test('Every section chosen is always fine', () {
    final all = {for (final q in children) q.category};
    expect(Sections.problem(all, [children]), isNull);
    expect(Sections.filter(children, null), same(children));
  });

  test('Filtering keeps only the chosen sections', () {
    final kept = Sections.filter(children, {'الجغرافيا'});
    expect(kept, isNotEmpty);
    expect(kept.every((q) => q.category == 'الجغرافيا'), isTrue);
  });

  testWidgets('The sheet blocks "تم" until the choice is enough', (
    tester,
  ) async {
    Set<String>? result = {'x'};
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const ValueKey('open'),
              onPressed: () async => result = await showSectionsSheet(
                context,
                banks: [children],
                current: null,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    FilledButton done() => tester.widget<FilledButton>(
      find.byKey(const ValueKey('sections-done')),
    );
    expect(done().onPressed, isNotNull);
    // Take sections away until too few remain.
    final keep = {'الجغرافيا', 'اللغة'};
    for (final name in {
      for (final q in children) q.category,
    }.difference(keep)) {
      await tester.ensureVisible(find.byKey(ValueKey('section-$name')));
      await tester.tap(find.byKey(ValueKey('section-$name')));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('sections-status')), findsOneWidget);
    expect(done().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('sections-all')));
    await tester.pump();
    expect(done().onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('sections-done')));
    await tester.pumpAndSettle();
    // Everything chosen means "no limit".
    expect(result, isNull);
  });

  testWidgets('Locked sheet: every section chosen, none can be changed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              key: const ValueKey('open'),
              onPressed: () => showSectionsSheet(
                context,
                banks: [children],
                current: null,
                locked: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sections-locked')), findsOneWidget);
    final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
    expect(chips.length, greaterThan(10));
    expect(chips.every((c) => c.selected && c.onSelected == null), isTrue);
  });

  testWidgets('Without the paid version the row is locked', (tester) async {
    Premium.owned.value = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionsRow(chosen: null, total: 14, onTap: () {}),
        ),
      ),
    );
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.textContaining('للنسخة المدفوعة'), findsOneWidget);
  });
}
