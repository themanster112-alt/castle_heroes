import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Adult replacement preserves size and matches all reviewed new questions',
    () {
      final rows = jsonDecode(
        File('data/adults_questions.json').readAsStringSync(),
      ) as List;
      final audit = jsonDecode(
        File('data/imports/adult_replacement_2026-10-25.json')
            .readAsStringSync(),
      ) as Map;
      final batch = jsonDecode(
        File('data/imports/verified_86_2026-10-25_adults.json')
            .readAsStringSync(),
      ) as Map;
      // Undo later owner audits, newest first (topic review, then plain
      // flag prompts and removed player photos), so this audit still checks
      // the historical bank.
      for (final file in [
        'giveaway_fixes_2026-11-20.json',
        'owner_bank_edits_2026-11-18.json',
        'owner_bank_edits_2026-11-14.json',
        'math_replacements_2026-11-13.json',
        'question_levels_2026-11-12.json',
        'question_fixes_2026-11-12.json',
        'question_explanations_2026-11-11.json',
        'question_review_2026-11-11.json',
        'question_cleanup_2026-11-11.json',
      ]) {
        final cleanup =
            jsonDecode(File('data/imports/$file').readAsStringSync()) as Map;
        final beforeCleanup = {
          for (final u in cleanup['updated'] as List)
            if (u['bank'] == 'adults') u['id']: u['before'],
        };
        rows
          ..setAll(0, [for (final row in rows) beforeCleanup[row['id']] ?? row])
          ..addAll([
            for (final r in cleanup['removed'] as List)
              if (r['bank'] == 'adults') r['record'],
          ]);
      }
      final byId = {for (final row in rows) row['id']: row};
      final sourceRows = {
        for (final row in batch['questions'] as List) row['source']: row,
      };

      // Snapshot of the bank right after this replacement; later batches
      // (ids from 398, added 2026-11-10) are excluded.
      final before = rows
          .where((row) => int.parse(row['id'] as String) < 398)
          .toList();
      expect(before.length, 272);
      expect(
        [
          for (final level in [1, 2, 3])
            before.where((row) => row['level'] == level).length,
        ],
        [45, 151, 76],
      );
      expect((audit['removed'] as List).length, 86);
      expect((audit['added'] as List).length, 86);
      for (final removed in audit['removed'] as List) {
        expect(byId.containsKey(removed['id']), isFalse);
        expect(removed['record']['level'], 1);
      }
      for (final added in audit['added'] as List) {
        final saved = byId[added['id']];
        final reviewed = sourceRows[added['source']];
        expect(saved, added['record']);
        expect(int.parse(added['id'] as String), greaterThan(311));
        expect(saved['level'], isIn([2, 3]));
        for (final field in [
          'question',
          'options',
          'correctOptionIndex',
          'level',
        ]) {
          expect(saved[field], reviewed[field]);
        }
        expect(reviewed['sources'], isNotEmpty);
        expect(reviewed['explanation'], isNotEmpty);
      }
    },
  );
}
