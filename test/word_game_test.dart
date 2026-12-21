import 'dart:math';

import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/word_game.dart';
import 'package:castle_heroes/word_search.dart';
import 'package:castle_heroes/word_search_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'Every theme fits its grid and every word is where it is said to be',
    () {
      for (final (themes, cycle, child) in [
        (childWordThemes, 0, true),
        (childWordThemes, 5, true),
        (adultWordThemes, 0, false),
        (adultWordThemes, 5, false),
      ]) {
        final directions = WordGrid.directionsFor(child: child, cycle: cycle);
        for (final theme in themes) {
          for (var seed = 0; seed < 5; seed++) {
            final grid = WordGrid.smallest(
              theme.words,
              directions,
              Random(seed),
            );
            for (final word in theme.words) {
              final place = grid.places[word]!;
              final cells = grid.line(place.start, place.dir, word.length - 1);
              expect(grid.read(cells), word, reason: '${theme.picture} $word');
            }
          }
        }
      }
    },
  );

  test('Themes: five distinct words of the right length', () {
    for (final theme in childWordThemes) {
      expect(theme.words.toSet().length, 5);
      for (final w in theme.words) {
        expect(w.length, inInclusiveRange(3, 5), reason: w);
      }
    }
    for (final theme in adultWordThemes) {
      expect(theme.words.toSet().length, 5);
      for (final w in theme.words) {
        expect(w.length, inInclusiveRange(3, 7), reason: w);
      }
    }
  });

  test('A finger line snaps to the nearest of the eight directions', () {
    final grid = WordGrid.generate(
      const ['شمس', 'صباح', 'شروق', 'ضوء', 'نهار'],
      8,
      WordGrid.allDirections,
      Random(1),
    );
    expect(grid.selection((2, 2), 3.1, .4), [(2, 2), (2, 3), (2, 4), (2, 5)]);
    expect(grid.selection((2, 5), -2, .2), [(2, 5), (2, 4), (2, 3)]);
    expect(grid.selection((0, 0), 2, 2), [(0, 0), (1, 1), (2, 2)]);
    expect(grid.selection((3, 3), 0.1, -2), [(3, 3), (2, 3), (1, 3)]);
    // The edge of the grid stops the line.
    expect(grid.selection((0, 6), 5, 0), [(0, 6), (0, 7)]);
    expect(grid.selection((4, 4), .1, .1), [(4, 4)]);
  });

  testWidgets('Dragging over the five words finishes the stage', (
    tester,
  ) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: WordGameScreen(
          stage: const JourneyStage(1, WarriorAge.adult),
          random: Random(4),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final state = tester.state(find.byType(WordGameScreen)) as dynamic;
    final WordGrid grid = state.gridForTest as WordGrid;
    final WordTheme theme = state.themeForTest as WordTheme;
    final box = tester.getRect(find.byKey(const ValueKey('words-grid')));
    final cell = box.width / grid.size;
    Offset at(Cell c) =>
        box.topLeft + Offset((c.$2 + .5) * cell, (c.$1 + .5) * cell);
    for (final word in theme.words) {
      final place = grid.places[word]!;
      final cells = grid.line(place.start, place.dir, word.length - 1);
      final gesture = await tester.startGesture(at(cells.first));
      await tester.pump();
      final from = at(cells.first), to = at(cells.last);
      for (var step = 1; step <= 6; step++) {
        await gesture.moveTo(Offset.lerp(from, to, step / 6)!);
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
      expect(
        state.foundForTest,
        greaterThan(theme.words.indexOf(word)),
        reason: '$word ${place.start} ${place.dir}',
      );
    }
    expect(state.foundForTest, 5);
    expect(state.wrongForTest, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(StageResultCard), findsOneWidget);
  });
}

typedef Cell = (int, int);
