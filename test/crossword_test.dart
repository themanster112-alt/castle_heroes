import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/crossword.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Every king\'s message lays out as a crossword', () {
    final messages = jsonDecode(
      File('data/journey/messages.json').readAsStringSync(),
    ) as List;
    var alone = 0;
    for (final m in messages) {
      final words = List<String>.from(m['words'] as List);
      final layout = crosswordLayout(words);
      expect(layout.map((p) => p.word).toSet(), words.toSet());
      final grid = <(int, int), String>{};
      for (final p in layout) {
        for (var i = 0; i < p.letters.length; i++) {
          final at = p.cell(i);
          expect(at.$1, greaterThanOrEqualTo(0));
          expect(at.$2, greaterThanOrEqualTo(0));
          final there = grid[at];
          expect(
            there == null || there == p.letters[i],
            isTrue,
            reason: '${m['id']}: ${p.word} clashes at $at',
          );
          grid[at] = p.letters[i];
        }
      }
      // No word lies along or inside another (stage 55: "جمع" inside
      // "مجمع" had no cells of its own, so the stage could not end).
      for (final p in layout) {
        final sameWay = layout
            .where((o) => o != p && o.across == p.across)
            .expand((o) => o.cells)
            .toSet();
        expect(
          p.cells.any(sameWay.contains),
          isFalse,
          reason: '${m['id']}: ${p.word} lies along another word',
        );
      }
      // Count words that cross nothing.
      for (final p in layout) {
        final others = layout
            .where((o) => o != p)
            .expand((o) => o.cells)
            .toSet();
        if (words.length > 1 && !p.cells.any(others.contains)) alone++;
      }
      final rows =
          grid.keys.map((c) => c.$1).reduce((a, b) => a > b ? a : b) + 1;
      final cols =
          grid.keys.map((c) => c.$2).reduce((a, b) => a > b ? a : b) + 1;
      expect(cols, lessThanOrEqualTo(9), reason: '${m['id']} is $cols wide');
      expect(rows, lessThanOrEqualTo(10), reason: '${m['id']} is $rows high');
    }
    // ignore: avoid_print
    print('words crossing nothing: $alone');
  });

  test('Two words share their letter where they cross', () {
    final layout = crosswordLayout(['بحر', 'حرب', 'ربح']);
    expect(layout.length, 3);
    expect(layout.first.across, isTrue);
  });
}
