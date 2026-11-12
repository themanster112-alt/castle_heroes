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
  };
  // The owner's later fixes are undone, to compare with the reviewed batch.
  final fixes = jsonDecode(
    File('data/imports/question_fixes_2026-11-12.json').readAsStringSync(),
  ) as Map;
  final beforeFixes = {
    for (final change in fixes['updated'] as List)
      (change['bank'], change['id']): change['before'],
  };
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
        for (final row in bank)
          row['question']: beforeFixes[(age, row['id'])] ?? row,
      };
      final additions = batch['questions'] as List;
      expect(additions.length, 30);
      expect(additions.where((row) => row['quranEvidence'] != null).length, 15);
      for (final row in additions) {
        final saved = byText[row['question']];
        expect(saved, isNotNull);
        expect(saved['options'], row['options']);
        expect(saved['correctOptionIndex'], row['correctOptionIndex']);
        expect(
          saved['level'],
          reviewedLevels[(age, saved['id'])] ?? row['level'],
        );
        if (row['quranEvidence'] != null) {
          expect(saved['level'], isIn([2, 3]));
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
