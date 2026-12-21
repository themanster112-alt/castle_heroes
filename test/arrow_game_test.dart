import 'dart:math';

import 'package:castle_heroes/arrow_game.dart';
import 'package:castle_heroes/arrow_puzzle.dart';
import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Every generated board can be cleared, in the order of placing', () {
    for (var seed = 0; seed < 60; seed++) {
      for (final (rows, cols, count, len) in [(8, 6, 8, 4), (11, 7, 16, 5)]) {
        final board = ArrowBoard.generate(
          rows: rows,
          cols: cols,
          count: count,
          maxLength: len,
          random: Random(seed),
        );
        expect(board.pieces.length, greaterThan(3), reason: 'seed $seed');
        for (var i = 0; i < board.pieces.length; i++) {
          expect(board.pull(i), isTrue, reason: 'seed $seed arrow $i');
        }
        expect(board.cleared, isTrue);
      }
    }
  });

  test('A blocked arrow cannot be pulled; a free one can', () {
    final board = ArrowBoard(3, 3, [
      const ArrowPiece([(1, 0), (1, 1)]), // points right
      const ArrowPiece([(1, 2), (0, 2)]), // points up, out of the way
    ]);
    expect(board.blocker(0), 1);
    expect(board.pull(0), isFalse);
    expect(board.free, 1);
    expect(board.pull(1), isTrue);
    expect(board.pull(0), isTrue);
    expect(board.cleared, isTrue);
  });

  test('Boards are harder than a free-for-all: some arrows start blocked', () {
    var blocked = 0, total = 0;
    for (var seed = 0; seed < 20; seed++) {
      final board = ArrowBoard.generate(
        rows: 8,
        cols: 6,
        count: 8,
        maxLength: 4,
        random: Random(seed),
      );
      blocked += board.blockedAtStart;
      total += board.pieces.length;
    }
    expect(blocked * 4, greaterThan(total));
  });

  testWidgets('Pulling every free arrow finishes the stage', (tester) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ArrowScreen(
          stage: const JourneyStage(1, WarriorAge.child),
          random: Random(3),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final state = tester.state(find.byType(ArrowScreen)) as dynamic;
    final ArrowBoard board = state.boardForTest as ArrowBoard;
    final boardBox = tester.getRect(find.byKey(const ValueKey('arrows-board')));
    final cell = boardBox.width / board.cols;
    var guard = 0;
    while (!board.cleared && guard++ < 50) {
      final free = board.free!;
      final (r, c) = board.pieces[free].cells.last;
      await tester.tapAt(
        boardBox.topLeft + Offset((c + .5) * cell, (r + .5) * cell),
      );
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(board.cleared, isTrue);
    expect(state.mistakesForTest, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StageResultCard), findsOneWidget);
  });

  testWidgets('Tapping a blocked arrow counts a mistake', (tester) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ArrowScreen(
          stage: const JourneyStage(1, WarriorAge.child),
          random: Random(5),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final state = tester.state(find.byType(ArrowScreen)) as dynamic;
    final ArrowBoard board = state.boardForTest as ArrowBoard;
    final blocked = [
      for (var i = 0; i < board.pieces.length; i++)
        if (board.blocker(i) != null) i,
    ];
    expect(blocked, isNotEmpty);
    final boardBox = tester.getRect(find.byKey(const ValueKey('arrows-board')));
    final cell = boardBox.width / board.cols;
    final (r, c) = board.pieces[blocked.first].cells.last;
    await tester.tapAt(
      boardBox.topLeft + Offset((c + .5) * cell, (r + .5) * cell),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.mistakesForTest, 1);
    expect(board.removed, isEmpty);
  });

  test('Late stages are dense mazes that can still always be cleared', () {
    for (final age in WarriorAge.values) {
      for (final cycle in [3, 4, 6, 10]) {
        for (var seed = 0; seed < 10; seed++) {
          final board = ArrowScreen.boardFor(age, cycle, Random(seed));
          var guard = 0;
          while (!board.cleared && guard++ < 999) {
            final free = board.free;
            expect(free, isNotNull, reason: '$age $cycle $seed');
            board.pull(free!);
          }
          expect(board.cleared, isTrue);
        }
      }
    }
    final hard = ArrowScreen.boardFor(WarriorAge.adult, 6, Random(1));
    final cells = hard.pieces.fold<int>(0, (a, p) => a + p.cells.length);
    expect(cells / (hard.rows * hard.cols), greaterThan(.7));
    expect(hard.pieces.length, greaterThan(25));
  });
}
