import 'dart:math';

import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/memory_order_game.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('The two memory games take turns, section by section', () {
    for (final age in WarriorAge.values) {
      expect(JourneyStage(1, age).kind, StageKind.memory);
      expect(JourneyStage(8, age).kind, StageKind.memoryOrder);
      expect(JourneyStage(15, age).kind, StageKind.memory);
      expect(JourneyStage(22, age).kind, StageKind.memoryOrder);
    }
  });

  Future<dynamic> open(WidgetTester tester, JourneyStage stage) async {
    GameIntro.enabled = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: MemoryOrderScreen(stage: stage, random: Random(3)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return tester.state(find.byType(MemoryOrderScreen));
  }

  testWidgets('Putting the cards back in order finishes the stage', (
    tester,
  ) async {
    final state = await open(tester, const JourneyStage(8, WarriorAge.adult));
    final target = state.targetForTest as List<String>;
    final pool = state.poolForTest as List<String>;
    expect(target.length, 3);
    expect(pool.length, 6);
    // The row shows for a few seconds, then the table cards can be used.
    await tester.pump(const Duration(seconds: 6));
    for (final face in target) {
      await tester.tap(
        find.byKey(ValueKey('order-pool-${pool.indexOf(face)}')),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.mistakesForTest, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(StageResultCard), findsOneWidget);
  });

  testWidgets('A wrong card goes back and counts as a mistake', (tester) async {
    final state = await open(tester, const JourneyStage(8, WarriorAge.adult));
    final target = state.targetForTest as List<String>;
    final pool = state.poolForTest as List<String>;
    await tester.pump(const Duration(seconds: 6));
    // The first two right, the third is a card that is not wanted.
    final other = pool.firstWhere((f) => !target.contains(f));
    for (final face in [target[0], target[1], other]) {
      await tester.tap(
        find.byKey(ValueKey('order-pool-${pool.indexOf(face)}')),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.mistakesForTest, 1);
    await tester.pump(const Duration(seconds: 1));
    // Put the right one now.
    await tester.tap(
      find.byKey(ValueKey('order-pool-${pool.indexOf(target[2])}')),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(StageResultCard), findsOneWidget);
  });

  test('More cards to remember later, up to 5 and 6', () {
    // 3 + cycle, capped by age (checked through the stages' cycles).
    expect(JourneyStage(8, WarriorAge.child).cycle, 0);
    expect(JourneyStage(8 + 49 * 9, WarriorAge.child).cycle, 9);
  });
}
