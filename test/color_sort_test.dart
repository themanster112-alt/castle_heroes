import 'dart:math';

import 'package:castle_heroes/color_sort.dart';
import 'package:castle_heroes/color_sort_game.dart';
import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/premium.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A pour runs 800 ms from its first frame, then the screen rebuilds.
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump();
}

void main() {
  test('Every generated puzzle can be solved, for every age and cycle', () {
    for (final age in WarriorAge.values) {
      for (var cycle = 0; cycle <= 10; cycle++) {
        final colors = ColorSortScreen.colorsFor(age, cycle);
        for (var seed = 0; seed < 5; seed++) {
          final puzzle = SortPuzzle.generate(
            colors: colors,
            random: Random(seed * 31 + cycle),
          );
          expect(puzzle.tubes.length, colors + 2);
          expect(puzzle.colors, colors);
          expect(puzzle.solved, isFalse);
          final way = puzzle.solution()!;
          final play = puzzle.copy();
          for (final (a, b) in way) {
            expect(play.pour(a, b), greaterThan(0));
          }
          expect(play.solved, isTrue, reason: '$age cycle $cycle seed $seed');
        }
      }
    }
  });

  test('Pouring moves the top run onto the same colour or an empty tube', () {
    final puzzle = SortPuzzle(4, [
      [0, 1, 1],
      [2, 1],
      [],
      [0, 0, 2, 2],
    ]);
    expect(puzzle.canPour(0, 1), isTrue);
    expect(puzzle.pour(0, 1), 2);
    expect(puzzle.tubes[1], [2, 1, 1, 1]);
    expect(puzzle.tubes[0], [0]);
    expect(puzzle.canPour(1, 3), isFalse, reason: 'full tube');
    expect(puzzle.canPour(3, 1), isFalse, reason: 'full tube');
    expect(puzzle.canPour(0, 3), isFalse, reason: 'different colour on top');
    expect(puzzle.canPour(0, 2), isTrue);
    expect(puzzle.canPour(2, 0), isFalse, reason: 'nothing to pour');
    expect(puzzle.canPour(0, 0), isFalse);
    expect(puzzle.solved, isFalse);
  });

  test('The games take turns with the mystery picture, section by section', () {
    StageKind at(int n) => JourneyStage(n, WarriorAge.adult).kind;
    expect(at(5), StageKind.eagleEye);
    expect(at(12), StageKind.colorSort);
    expect(at(19), StageKind.eagleEye);
    expect(at(26), StageKind.colorSort);
    expect(at(33), StageKind.eagleEye);
    expect(at(40), StageKind.colorSort);
  });

  testWidgets('Following the hints finishes the stage', (tester) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ColorSortScreen(
          stage: const JourneyStage(12, WarriorAge.child),
          random: Random(4),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final state = tester.state(find.byType(ColorSortScreen)) as dynamic;
    final SortPuzzle puzzle = state.puzzleForTest as SortPuzzle;
    var guard = 0;
    while (!puzzle.solved && guard++ < 300) {
      final (a, b) = state.nextStepForTest as (int, int);
      await tester.tap(find.byKey(ValueKey('sort-tube-$a')));
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('sort-tube-$b')));
      await settle(tester);
    }
    expect(state.puzzleForTest.solved, isTrue);
    expect(state.movesForTest, greaterThan(0));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StageResultCard), findsOneWidget);
  });

  testWidgets('Undo takes back a pour; a wrong target just moves the choice', (
    tester,
  ) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ColorSortScreen(
          stage: const JourneyStage(12, WarriorAge.adult),
          random: Random(2),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final state = tester.state(find.byType(ColorSortScreen)) as dynamic;
    final (a, b) = (state.puzzleForTest as SortPuzzle).solution()!.first;
    await tester.tap(find.byKey(ValueKey('sort-tube-$a')));
    await settle(tester);
    await tester.tap(find.byKey(ValueKey('sort-tube-$b')));
    await settle(tester);
    expect(state.movesForTest, 1);
    await tester.tap(find.byKey(const ValueKey('sort-undo')));
    await settle(tester);
    expect(state.movesForTest, 0);
  });

  test('A board with no pour left is stuck; a generated one is not', () {
    final stuck = SortPuzzle(2, [
      [0, 1],
      [1, 0],
    ]);
    expect(stuck.solvable(), isFalse);
    final fresh = SortPuzzle.generate(colors: 5, random: Random(1));
    expect(fresh.solvable(), isTrue);
    expect(
      SortPuzzle(2, [
        [0, 0],
        [1, 1],
      ]).solvable(),
      isTrue,
    );
  });

  /// A small board and a first pour that leaves it with no way out.
  (SortPuzzle, int, int) deadEnd() {
    for (var seed = 0; seed < 400; seed++) {
      final random = Random(seed);
      final balls = [
        for (var c = 0; c < 3; c++) ...[c, c, c],
      ]..shuffle(random);
      final puzzle = SortPuzzle(3, [
        balls.sublist(0, 3),
        balls.sublist(3, 6),
        balls.sublist(6, 9),
        [],
      ]);
      if (puzzle.solvable() != true) continue;
      for (var a = 0; a < 4; a++) {
        for (var b = 0; b < 4; b++) {
          if (!puzzle.canPour(a, b)) continue;
          final after = puzzle.copy()..pour(a, b);
          if (after.solvable() == false) return (puzzle, a, b);
        }
      }
    }
    throw StateError('no dead end found');
  }

  testWidgets(
    'Nothing is checked while playing; help rewinds from a dead end',
    (tester) async {
      GameIntro.enabled = false;
      SharedPreferences.setMockInitialValues({});
      final (puzzle, a, b) = deadEnd();
      await tester.pumpWidget(
        MaterialApp(
          home: ColorSortScreen(
            stage: const JourneyStage(12, WarriorAge.adult),
            puzzle: puzzle,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final state = tester.state(find.byType(ColorSortScreen)) as dynamic;
      await tester.tap(find.byKey(ValueKey('sort-tube-$a')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(ValueKey('sort-tube-$b')));
      await settle(tester);
      // No message by itself.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect((state.puzzleForTest as SortPuzzle).solvable(), isFalse);
      // Help says so and takes the board back to a place with a way out.
      await tester.tap(find.byKey(const ValueKey('sort-hint')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(state.movesForTest, 0);
      expect((state.puzzleForTest as SortPuzzle).solvable(), isTrue);
      expect(state.nextStepForTest, isNotNull);
    },
  );

  Future<dynamic> openSort(WidgetTester tester) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ColorSortScreen(
          stage: const JourneyStage(12, WarriorAge.adult),
          random: Random(4),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return tester.state(find.byType(ColorSortScreen));
  }

  testWidgets('Without a ready ad the extra tube says so and adds nothing', (
    tester,
  ) async {
    Premium.owned.value = false;
    final state = await openSort(tester);
    final before = (state.puzzleForTest as SortPuzzle).tubes.length;
    await tester.tap(find.byKey(const ValueKey('sort-extra')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SnackBar), findsOneWidget);
    expect((state.puzzleForTest as SortPuzzle).tubes.length, before);
    expect(state.extraForTest, isFalse);
  });

  testWidgets('The paid version gets the extra tube once, undo keeps it', (
    tester,
  ) async {
    Premium.owned.value = true;
    addTearDown(() => Premium.owned.value = false);
    final state = await openSort(tester);
    final before = (state.puzzleForTest as SortPuzzle).tubes.length;
    await tester.tap(find.byKey(const ValueKey('sort-extra')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.extraForTest, isTrue);
    expect((state.puzzleForTest as SortPuzzle).tubes.length, before + 1);
    expect((state.puzzleForTest as SortPuzzle).tubes.last, isEmpty);
    // A pour, then undo: the tube is still there.
    final (a, b) = state.nextStepForTest as (int, int);
    await tester.tap(find.byKey(ValueKey('sort-tube-$a')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ValueKey('sort-tube-$b')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('sort-undo')));
    await tester.pump(const Duration(milliseconds: 300));
    expect((state.puzzleForTest as SortPuzzle).tubes.length, before + 1);
    // The button is used up.
    final button = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('sort-extra')),
    );
    expect(button.onPressed, isNull);
    // Hints still work on the longer board.
    expect(state.nextStepForTest, isNotNull);
  });
}
