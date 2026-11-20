import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Football-player photo questions are removed for image rights', () {
    final rows = jsonDecode(
      File('data/adults_questions.json').readAsStringSync(),
    ) as List;
    final cleanup = jsonDecode(
      File('data/imports/question_cleanup_2026-11-11.json').readAsStringSync(),
    ) as Map;
    final removed = [for (final r in cleanup['removed'] as List) r['id']];
    expect(removed, ['280', '281']);
    expect(rows.any((row) => removed.contains(row['id'])), isFalse);
    // Since 2026-11-17 player photos come only from Wikimedia Commons with a
    // free license, each one credited in lib/image_credits.dart.
    final credits = File('lib/image_credits.dart').readAsStringSync();
    for (final name in ['kaka', 'ronaldinho']) {
      expect(File('assets/question_photos/$name.jpg').existsSync(), isTrue);
      expect(credits, contains("'$name',"));
    }
  });
  test(
    'Production banks have explicit difficulties, unique IDs and valid answers',
    () {
      for (final name in ['children', 'adults']) {
        final rows = jsonDecode(
          File('data/${name}_questions.json').readAsStringSync(),
        ) as List;
        final ids = <String>{};
        final levels = <int>{};
        for (final row in rows) {
          expect(
            ids.add(row['id'] as String),
            isTrue,
            reason: '$name duplicate ${row['id']}',
          );
          expect(row['level'], isIn([1, 2, 3]), reason: '$name/${row['id']}');
          levels.add(row['level'] as int);
          expect(row['question'], isNotEmpty);
          expect(row['category'], isA<String>());
          expect((row['category'] as String).trim(), isNotEmpty);
          final options = (row['options'] as List).cast<String>();
          expect(options.length, 3);
          expect(options.toSet().length, 3);
          expect(options.every((option) => option.trim().isNotEmpty), isTrue);
          expect(row['correctOptionIndex'], isIn([0, 1, 2]));
        }
        expect(levels, {1, 2, 3});
      }
    },
  );
  test('Basic knowledge stays easy and imports retain content with reviewed levels', () {
    // The owner's reviews of the whole bank, oldest first.
    final ownerReviews = [
      for (final file in [
        'owner_bank_edits_2026-11-14.json',
        'owner_bank_edits_2026-11-18.json',
        'giveaway_fixes_2026-11-20.json',
      ])
        jsonDecode(File('data/imports/$file').readAsStringSync()) as Map,
    ];
    final cleanup = jsonDecode(
      File('data/imports/question_cleanup_2026-10-25.json').readAsStringSync(),
    ) as Map;
    final reviewedLevels = {
      for (final change in cleanup['updated'] as List)
        (change['bank'], change['id']): change['after']['level'],
      // The owner's level decisions of 2026-11-13 (Quran questions hard to
      // medium, maqluba easy).
      for (final change
          in (jsonDecode(
                File('data/imports/level_review_2026-11-13.json')
                    .readAsStringSync(),
              ) as Map)['updated']
              as List)
        (change['bank'], change['id']): change['after']['level'],
      // The owner's reviews of the whole bank (2026-11-14, 2026-11-18).
      for (final review in ownerReviews)
        for (final change in review['updated'] as List)
          (change['bank'], change['id']): change['after']['level'],
    };
    for (final name in ['children', 'adults']) {
      final rows = jsonDecode(
        File('data/${name}_questions.json').readAsStringSync(),
      ) as List;
      final byId = {for (final row in rows) row['id']: row};
      for (final id
          in name == 'children' ? ['135', '144'] : ['88', '106', '298']) {
        expect(byId[id]['level'], 1);
      }
      if (name == 'adults') {
        final batch = jsonDecode(
          File('data/imports/hard_questions_2026-10-22.json')
              .readAsStringSync(),
        ) as Map;
        final byText = {for (final row in rows) row['question']: row};
        // Flag prompts were simplified on 2026-11-11; map old texts by id.
        final cleanup = jsonDecode(
          File('data/imports/question_cleanup_2026-11-11.json')
              .readAsStringSync(),
        ) as Map;
        for (final u in cleanup['updated'] as List) {
          byText[u['before']['question']] = rows.firstWhere(
            (row) => row['id'] == u['id'],
          );
        }
        final removedTexts = {
          for (final audit in [cleanup, ...ownerReviews])
            for (final r in audit['removed'] as List) r['record']['question'],
        };
        // Options the owner changed later are compared as before (the
        // oldest review's "before" wins).
        final ownerBefore = {
          for (final review in ownerReviews.reversed)
            for (final u in review['updated'] as List)
              if (u['bank'] == 'adults') u['id']: u['before'],
        };
        for (final imported in batch['questions'] as List) {
          if (removedTexts.contains(imported['question'])) continue;
          final saved = byText[imported['question']];
          expect(saved, isNotNull);
          expect(
            saved['level'],
            reviewedLevels[(name, saved['id'])] ?? imported['level'],
          );
          expect(
            (ownerBefore[saved['id']] ?? saved)['options'],
            imported['options'],
          );
          expect(saved['correctOptionIndex'], imported['correctOptionIndex']);
          expect(saved['flagUrl'], imported['flagUrl']);
        }
      }
    }
  });
}
