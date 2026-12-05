import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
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
    // The owner's decision of 2026-12-02: the cuneiform question is hard.
    ('children', '214'): 3,
  };
  // Levels the owner changed on 2026-12-05 (well-known facts easy, both ways);
  // those questions are no longer compared with the old reviews.
  final reviewedAgain = {
    for (final change
        in (jsonDecode(
              File('data/imports/level_review_2026-12-05.json')
                  .readAsStringSync(),
            ) as Map)['updated']
            as List)
      (change['bank'], change['id']),
  };
  // The owner's later edits are undone (newest first, so the oldest audit's
  // "before" wins), to compare with the reviewed batch.
  final later = [
    for (final file in [
      'giveaway_fixes_2026-11-20.json',
      'owner_bank_edits_2026-11-18.json',
      'owner_bank_edits_2026-11-14.json',
      'math_replacements_2026-11-13.json',
      'question_levels_2026-11-12.json',
      'question_fixes_2026-11-12.json',
    ])
      jsonDecode(File('data/imports/$file').readAsStringSync()) as Map,
  ];
  final beforeFixes = <(Object?, Object?), Object?>{
    for (final audit in later)
      for (final change in audit['updated'] as List)
        (change['bank'], change['id']): change['before'],
  };
  final removedLater = [
    for (final audit in later)
      for (final r in audit['removed'] as List? ?? const []) r,
  ];
  test('All sixty reviewed additions match their bank and religious levels stay medium/hard', () {
    for (final age in ['children', 'adults']) {
      final batch = jsonDecode(
        File('data/imports/verified_60_2026-10-22_$age.json')
            .readAsStringSync(),
      ) as Map;
      final bank = jsonDecode(
        File('data/${age}_questions.json').readAsStringSync(),
      ) as List;
      final byText = {
        for (final row in [
          ...bank,
          for (final r in removedLater)
            if (r['bank'] == age) r['record'],
        ])
          (beforeFixes[(age, row['id'])] as Map? ?? row)['question']:
              beforeFixes[(age, row['id'])] ?? row,
      };
      final additions = batch['questions'] as List;
      expect(additions.length, 30);
      expect(additions.where((row) => row['quranEvidence'] != null).length, 15);
      for (final row in additions) {
        final saved = byText[row['question']];
        expect(saved, isNotNull);
        expect(saved['options'], row['options']);
        expect(saved['correctOptionIndex'], row['correctOptionIndex']);
        final again = reviewedAgain.contains((age, saved['id']));
        if (!again) {
          expect(
            saved['level'],
            reviewedLevels[(age, saved['id'])] ?? row['level'],
          );
        }
        if (row['quranEvidence'] != null) {
          if (!again) expect(saved['level'], isIn([2, 3]));
          expect(
            (row['sources'] as List).every(
              (url) => (url as String).startsWith('https://quran.com/'),
            ),
            isTrue,
          );
        }
      }
    }
  });
}
