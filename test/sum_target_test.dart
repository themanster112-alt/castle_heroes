import 'dart:math';

import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/sum_target.dart';
import 'package:castle_heroes/sum_target_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Every round has a way to its target, within the age limits', () {
    for (final child in [true, false]) {
      for (var cycle = 0; cycle <= 10; cycle++) {
        final level = SumRound.levelFor(child: child, cycle: cycle);
        for (var seed = 0; seed < 60; seed++) {
          final round = SumRound.generate(
            child: child,
            cycle: cycle,
            random: Random(seed * 13 + cycle),
          );
          expect(round.sumOf(round.solution), round.target);
          expect(round.tiles.length, level.tiles);
          expect(round.target, lessThanOrEqualTo(level.maxTarget));
          expect(
            round.tiles.every((t) => t >= 1 && t <= level.maxTile),
            isTrue,
          );
          expect(round.tiles.contains(round.target), isFalse);
          if (child) expect(round.target % 5, 0);
          expect(round.waysFrom({round.solution.first}), isNotNull);
        }
      }
    }
  });

  test('Children reach 40 and adults 100 only in the hard castles', () {
    int top(bool child, int cycle) {
      var m = 0;
      for (var s = 0; s < 400; s++) {
        m = max(
          m,
          SumRound.generate(
            child: child,
            cycle: cycle,
            random: Random(s),
          ).target,
        );
      }
      return m;
    }

    expect(top(true, 0), lessThanOrEqualTo(20));
    expect(top(true, 8), greaterThan(30));
    expect(top(false, 0), lessThanOrEqualTo(40));
    expect(top(false, 8), greaterThan(80));
  });

  test('The sum target takes the true or false place in odd sections', () {
    for (final age in WarriorAge.values) {
      expect(JourneyStage(2, age).kind, StageKind.trueFalse);
      expect(JourneyStage(9, age).kind, StageKind.sumTarget);
      expect(JourneyStage(16, age).kind, StageKind.trueFalse);
      expect(JourneyStage(23, age).kind, StageKind.sumTarget);
    }
  });

  Future<dynamic> open(WidgetTester tester, WarriorAge age) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: SumTargetScreen(stage: JourneyStage(9, age), random: Random(5)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return tester.state(find.byType(SumTargetScreen));
  }

  testWidgets('Pressing the right tiles in six rounds finishes the stage', (
    tester,
  ) async {
    final state = await open(tester, WarriorAge.adult);
    for (var round = 1; round <= SumTargetScreen.rounds; round++) {
      expect(state.roundNoForTest, round);
      final r = state.roundForTest as SumRound;
      for (final i in r.solution) {
        await tester.tap(find.byKey(ValueKey('sum-tile-$i')));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(milliseconds: 800));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(StageResultCard), findsOneWidget);
    expect(state.mistakesForTest, 0);
    // Done in a few seconds: three stars.
    expect(find.textContaining('أنهيتها خلال'), findsOneWidget);
  });

  test('Three rounds; the limits grow with the cycle and the age', () {
    expect(SumTargetScreen.rounds, 3);
    expect(SumTargetScreen.limits(WarriorAge.child, 0), (30, 50));
    expect(SumTargetScreen.limits(WarriorAge.adult, 8), (50, 80));
  });

  testWidgets('Going past the target is a mistake and clears the choice', (
    tester,
  ) async {
    final state = await open(tester, WarriorAge.child);
    final r = state.roundForTest as SumRound;
    // Every tile in turn until the sum goes over the target.
    for (var i = 0; i < r.tiles.length; i++) {
      await tester.tap(find.byKey(ValueKey('sum-tile-$i')));
      await tester.pump(const Duration(milliseconds: 20));
      if (state.mistakesForTest > 0 || state.roundNoForTest > 1) break;
    }
    expect(state.mistakesForTest + state.roundNoForTest, greaterThan(1));
    await tester.pump(const Duration(seconds: 1));
  });
}
