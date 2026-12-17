import 'dart:math';

import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/memory_game.dart';
import 'package:castle_heroes/question_history.dart';
import 'package:castle_heroes/vault_game.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bank extends QuestionRepository {
  final List<RaceQuestion> questions;
  const _Bank(this.questions);
  @override
  Future<QuestionBank> load(WarriorAge age) async => QuestionBank(questions);
}

void main() {
  testWidgets('Memory: one peek turns every card up and costs two mistakes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: MemoryGameScreen(
          stage: const JourneyStage(1, WarriorAge.adult),
          random: Random(1),
        ),
      ),
    );
    // Not during the preview.
    await tester.tap(find.byKey(const ValueKey('memory-peek')));
    await tester.pump();
    expect(find.textContaining('الأخطاء: 2'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('الأخطاء: 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('memory-peek')));
    await tester.pump();
    expect(find.textContaining('الأخطاء: 2'), findsOneWidget);
    // Once only.
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('memory-peek')))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Vault: narrowing keeps the code, once, and costs a point', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    final bank = [
      for (var i = 0; i < 3; i++)
        RaceQuestion.fromJson({
          'id': '$i',
          'question': 'كم عدد $i؟',
          'options': ['${60 + i}', '5', '9'],
          'correctOptionIndex': 0,
          'level': 2,
        }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: VaultScreen(
          stage: const JourneyStage(11, WarriorAge.adult),
          repository: _Bank(bank),
          random: Random(2),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(VaultScreen)) as dynamic;
    final code = state.codeForTest as int;
    final width = (state.highForTest as int) - (state.lowForTest as int);
    await tester.ensureVisible(
      find.byKey(const ValueKey('vault-narrow')).first,
    );
    await tester.tap(find.byKey(const ValueKey('vault-narrow')).first);
    await tester.pumpAndSettle();
    final low = state.lowForTest as int, high = state.highForTest as int;
    expect(high - low, lessThan(width));
    expect(code, inInclusiveRange(low, high));
    // One help a vault.
    expect(find.byKey(const ValueKey('vault-narrow')), findsNothing);
    // Opened at the first try, yet one point only (the help cost one).
    state.dialCodeForTest();
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('vault-try')));
    await tester.tap(find.byKey(const ValueKey('vault-try')));
    await tester.pump();
    expect(state.pointsForTest, 1);
  });
}
