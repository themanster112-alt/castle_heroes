import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final audit = jsonDecode(
    File('data/imports/question_cleanup_2026-10-25.json').readAsStringSync(),
  ) as Map;
  final replacements = jsonDecode(
    File('data/imports/adult_replacement_2026-10-25.json').readAsStringSync(),
  ) as Map;
  final replacedAdults = {
    for (final row in replacements['removed'] as List) row['id']: row['record'],
  };
  // Later owner edits are compared against their own audits; the oldest
  // audit's "before" wins (listed last).
  final later = {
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
    ])
      for (final u
          in (jsonDecode(File('data/imports/$file').readAsStringSync())
                  as Map)['updated']
              as List)
        '${u['bank']}/${u['id']}': u['before'],
  };
  final banks = {
    for (final age in ['children', 'adults'])
      age: {
        for (final row in jsonDecode(
          File('data/${age}_questions.json').readAsStringSync(),
        ) as List)
          row['id'] as String: row as Map,
      },
  };

  test(
    'Removed questions stay archived and no reviewed changes lose provenance',
    () {
      expect((audit['removed'] as List).length, 57);
      for (final row in audit['removed'] as List) {
        expect(banks[row['bank']]!.containsKey(row['id']), isFalse);
        expect(row['record']['id'], row['id']);
        expect(row['record']['question'], isNotEmpty);
        expect(row['reasons'], isNotEmpty);
      }
      for (final row in audit['updated'] as List) {
        if (row['bank'] == 'adults' && replacedAdults.containsKey(row['id'])) {
          expect(replacedAdults[row['id']], row['after']);
          expect(banks['adults']!.containsKey(row['id']), isFalse);
        } else {
          expect(
            later['${row['bank']}/${row['id']}'] ??
                banks[row['bank']]![row['id']],
            row['after'],
          );
        }
        expect(row['after']['id'], row['before']['id']);
        expect(row['after']['category'], row['before']['category']);
      }
    },
  );

  test(
    'Time choices display clock times and the positive-square puzzle is unique',
    () {
      final train = banks['adults']!['137']!;
      final options = (train['options'] as List).cast<String>();
      final arrivalMinutes = 6 * 60 + 150;
      expect(options, ['9:00 صباحًا', '8:30 صباحًا', '8:00 صباحًا']);
      expect(
        options[train['correctOptionIndex'] as int],
        '${arrivalMinutes ~/ 60}:${arrivalMinutes % 60} صباحًا',
      );

      final puzzle = banks['adults']!['88']!;
      final values = (puzzle['options'] as List).map(
        (v) => int.parse(v as String),
      );
      expect(values.where((v) => v > 0 && v * v == v).toList(), [1]);
      expect(puzzle['question'], contains('الموجب'));
      expect(puzzle['options'][puzzle['correctOptionIndex']], '1');
      final ratio = banks['adults']!['257']!;
      expect(ratio['options'], ['1.618', '3.142', '2.718']);
      expect(ratio['options'][ratio['correctOptionIndex']], '1.618');
    },
  );

  test(
    'Each formerly colliding flag question remains available in one match',
    () {
      const ids = ['95', '97', '98', '101', '113', '115', '117', '162', '164'];
      final questions = [
        for (final id in ids)
          RaceQuestion.fromJson(
            Map<String, dynamic>.from(banks['adults']![id]!),
          ),
      ];
      final game = RaceMatch([questions]);
      game.answeredCounts[0][0] = 1;
      final delivered = <String>{};
      for (var i = 0; i < ids.length; i++) {
        expect(game.chooseLevel(2), isTrue);
        expect(delivered.add(game.current!.id), isTrue);
        game.submit(game.current!.answer);
        game.nextTurn();
      }
      expect(delivered, ids.toSet());
      expect(game.available(2), isEmpty);
    },
  );
}
