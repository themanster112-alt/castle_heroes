import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/king_message.dart';
import 'package:castle_heroes/memory_game.dart';
import 'package:castle_heroes/mystery_picture.dart';
import 'package:castle_heroes/ordering_game.dart';
import 'package:castle_heroes/question_history.dart';
import 'package:castle_heroes/true_false_game.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

RaceQuestion question(int id, int level) => RaceQuestion.fromJson({
  'id': '$id',
  'question': 'سؤال $id',
  'options': ['أ$id', 'ب$id', 'ج$id'],
  'correctOptionIndex': 0,
  'level': level,
});

void main() {
  gameTests();
  contentTests();
  test('Six kinds repeat; the sixth is the question castle', () {
    final kinds = [
      for (var n = 1; n <= 12; n++) JourneyStage(n, WarriorAge.adult).kind,
    ];
    expect(kinds.first, StageKind.memory);
    expect(kinds[5], StageKind.castle);
    expect(kinds.sublist(6), kinds.sublist(0, 6));
    expect(JourneyStage(7, WarriorAge.adult).cycle, 1);
  });

  test('Every castle is whole; the first has two hard questions', () {
    for (final age in WarriorAge.values) {
      for (var n = 6; n <= 60; n += 6) {
        final stage = JourneyStage(n, age);
        expect(stage.stoneLevels.length, RaceMatch.stationCount);
        expect(stage.easyStones, greaterThanOrEqualTo(0));
      }
    }
    expect(JourneyStage(6, WarriorAge.adult).hardStones, 2);
    expect(
      JourneyStage(12, WarriorAge.adult).hardStones,
      greaterThan(JourneyStage(6, WarriorAge.adult).hardStones),
    );
    expect(
      JourneyStage(30, WarriorAge.child).hardStones,
      lessThan(JourneyStage(30, WarriorAge.adult).hardStones),
    );
  });

  test('Castle stars come from the score; one star is the stage win', () {
    final stage = JourneyStage(6, WarriorAge.adult);
    expect(stage.starsFor(stage.oneStar - 1), 0);
    expect(stage.starsFor(stage.oneStar), 1);
    expect(stage.starsFor(stage.twoStars), 2);
    expect(stage.starsFor(stage.maxPoints), 3);
  });

  test('A castle without easy stones opens medium at once', () {
    final stage = JourneyStage(30, WarriorAge.adult);
    expect(stage.easyStones, 0);
    final bank = [for (var i = 0; i < 60; i++) question(i, i % 3 + 1)];
    final game = RaceMatch(
      [bank],
      castle: true,
      stoneLevels: stage.stoneLevels,
      soloTarget: stage.oneStar,
    );
    expect(game.levelOfStone(1), 2);
    expect(game.canChooseStone(1), isTrue);
    expect(game.canChooseStone(14), isFalse, reason: 'hard waits for medium');
    expect(game.soloWin, stage.oneStar);
  });

  test('Progress keeps the best stars and opens the next stage', () async {
    SharedPreferences.setMockInitialValues({});
    final first = JourneyStage(1, WarriorAge.child);
    var stars = await JourneyProgress.load(WarriorAge.child);
    expect(JourneyProgress.stageOpen(stars, 2), isFalse);
    expect(JourneyProgress.current(stars), 1);
    await JourneyProgress.record(first, 2);
    await JourneyProgress.record(first, 1);
    stars = await JourneyProgress.load(WarriorAge.child);
    expect(stars.first, 2);
    expect(JourneyProgress.stageOpen(stars, 2), isTrue);
    expect(JourneyProgress.current(stars), 2);
    expect(await JourneyProgress.load(WarriorAge.adult), isEmpty);
  });

  testWidgets('Memory: preview, then matching every pair gives 3 stars', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const stage = JourneyStage(1, WarriorAge.adult);
    await tester.pumpWidget(
      MaterialApp(
        home: MemoryGameScreen(stage: stage, random: Random(1)),
      ),
    );
    expect(find.textContaining('احفظ الكروت'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('طابق الأزواج'), findsOneWidget);
    // Read the faces from the cards' keys order by tapping in pairs.
    final state = tester.state(find.byType(MemoryGameScreen));
    final cards = (state as dynamic).cardsForTest as List<String>;
    final done = <int>{};
    for (var i = 0; i < cards.length; i++) {
      if (done.contains(i)) continue;
      final j = [
        for (var k = i + 1; k < cards.length; k++)
          if (cards[k] == cards[i]) k,
      ].first;
      await tester.tap(find.byKey(ValueKey('memory-card-$i')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('memory-card-$j')));
      await tester.pump(const Duration(milliseconds: 300));
      done.addAll([i, j]);
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(3));
    expect((await JourneyProgress.load(WarriorAge.adult)).first, 3);
  });
}

class _Bank extends QuestionRepository {
  final List<RaceQuestion> questions;
  const _Bank(this.questions);
  @override
  Future<QuestionBank> load(WarriorAge age) async => QuestionBank(questions);
}

void gameTests() {
  test('Mystery picture keeps questions answered by the picture', () {
    RaceQuestion photo(String text) => RaceQuestion.fromJson({
      'id': '${text.length}',
      'question': text,
      'options': ['أ', 'ب', 'ج'],
      'correctOptionIndex': 0,
      'level': 1,
      'flagUrl': 'assets/flags/sa.png',
    });
    expect(isPictureQuestion(photo('لأي دولة هذا العلم؟')), isTrue);
    expect(isPictureQuestion(photo('من هذا اللاعب؟')), isTrue);
    expect(isPictureQuestion(photo('ما عاصمة السودان؟')), isFalse);
    expect(
      isPictureQuestion(photo('في أي مدينة يقع ملعب «الجوهرة» الظاهر؟')),
      isFalse,
    );
  });

  testWidgets('True or false: five claims in the first castle', (tester) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    const stage = JourneyStage(2, WarriorAge.adult);
    final bank = [for (var i = 0; i < 12; i++) question(i, 1)];
    await tester.pumpWidget(
      MaterialApp(
        home: TrueFalseScreen(stage: stage, repository: _Bank(bank)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tf-claim')), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const ValueKey('tf-right')));
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
  });

  testWidgets('Mystery picture: a hint costs a star', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    const stage = JourneyStage(3, WarriorAge.adult);
    final bank = [
      for (var i = 0; i < 5; i++)
        RaceQuestion.fromJson({
          'id': '$i',
          'question': 'لأي دولة هذا العلم $i؟',
          'options': ['صح$i', 'خطأ$i', 'غلط$i'],
          'correctOptionIndex': 0,
          'level': 2,
          'flagUrl': 'assets/flags/sa.png',
        }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: MysteryPictureScreen(stage: stage, repository: _Bank(bank)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('لأي دولة هذا العلم'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mystery-hint-2')));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.ensureVisible(
        find.byKey(const ValueKey('mystery-option-0')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mystery-option-0')));
      await tester.pump(const Duration(milliseconds: 1700));
    }
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[2], 2);
  });
}

void contentTests() {
  test('Journey content: every message word uses the wheel letters once', () {
    final messages = jsonDecode(
      File('data/journey/messages.json').readAsStringSync(),
    ) as List;
    for (final m in messages) {
      for (final word in [...m['words'] as List, ...m['extra'] as List]) {
        final pool = List<String>.from(m['letters'] as List);
        for (final ch in (word as String).split('')) {
          expect(pool.remove(ch), isTrue, reason: '${m['id']} $word');
        }
      }
    }
    final sets = jsonDecode(
      File('data/journey/ordering.json').readAsStringSync(),
    ) as List;
    for (final s in sets) {
      expect((s['items'] as List).length, 4, reason: s['id'] as String);
    }
  });

  testWidgets('Ordering: the right order solves a set', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const stage = JourneyStage(4, WarriorAge.adult);
    final set = OrderingSet('t', 'رتّب', 'all', 1, [
      for (final t in ['أ', 'ب', 'ج', 'د']) (t, null),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: OrderingScreen(stage: stage, sets: [set, set, set]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ordering-prompt')), findsOneWidget);
    for (var round = 0; round < 3; round++) {
      final state = tester.state(find.byType(OrderingScreen)) as dynamic;
      state.solveForTest();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ordering-check')));
      await tester.pump(const Duration(milliseconds: 2300));
    }
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[3], 3);
  });

  testWidgets('King message: finding every word gives 3 stars', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const stage = JourneyStage(5, WarriorAge.adult);
    const message = KingMessage('t', 'all', ['ب', 'ح', 'ر'], ['بحر', 'حرب'], [
      'ربح',
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: KingMessageScreen(stage: stage, message: message),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(KingMessageScreen)) as dynamic;
    state.writeForTest('ربح');
    await tester.pump();
    expect(find.textContaining('كلمة إضافية'), findsOneWidget);
    state.writeForTest('بحر');
    state.writeForTest('حرب');
    await tester.pump();
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[4], 3);
  });
}
