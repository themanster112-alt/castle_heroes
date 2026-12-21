import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/king_message.dart';
import 'package:castle_heroes/memory_game.dart';
import 'package:castle_heroes/mystery_picture.dart';
import 'package:castle_heroes/ordering_game.dart';
import 'package:castle_heroes/question_history.dart';
import 'package:castle_heroes/true_false_game.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/spy_game.dart';
import 'package:castle_heroes/stage_questions.dart';
import 'package:castle_heroes/vault_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  test('Every section plays seven games; a kingdom ends at its castle', () {
    final kinds = [
      for (var n = 1; n <= 21; n++) JourneyStage(n, WarriorAge.adult).kind,
    ];
    expect(kinds.sublist(0, 7), [
      StageKind.memory,
      StageKind.trueFalse,
      StageKind.words,
      StageKind.arrows,
      StageKind.eagleEye,
      StageKind.message,
      // The first kingdom's last game is the true or false (twice).
      StageKind.trueFalse,
    ]);
    // The second section is the same, but the memory order takes the place of
    // the card flipping and the colour sort that of the mystery picture (they
    // alternate, section by section).
    expect(kinds.sublist(7, 14), [
      StageKind.memoryOrder,
      StageKind.sumTarget,
      ...kinds.sublist(9, 11),
      StageKind.colorSort,
      ...kinds.sublist(12, 14),
    ]);
    expect(kinds.sublist(9, 11), kinds.sublist(2, 4));
    expect(kinds[12], kinds[5]);
    expect(kinds[13], kinds[6]);
    expect(kinds.last, StageKind.castle);
    expect(kinds.where((k) => k == StageKind.castle).length, 1);
    expect(StageKind.values.toSet(), {
      ...kinds,
      StageKind.vault,
      StageKind.plurals,
      StageKind.antonyms,
      StageKind.ordering,
      StageKind.spy,
    });
    expect(JourneyStage(22, WarriorAge.adult).kind, StageKind.memoryOrder);
    expect(JourneyStage(49, WarriorAge.adult).kind, StageKind.castle);
    // The games grow harder every seven sections (the hardest from 99).
    expect(JourneyStage(49, WarriorAge.adult).cycle, 0);
    expect(JourneyStage(50, WarriorAge.adult).cycle, 1);
    expect(JourneyStage(99, WarriorAge.adult).cycle, 2);
  });

  test('Each kingdom brings a new last game, then they take turns', () {
    StageKind slot(int n) => JourneyStage(n, WarriorAge.adult).kind;
    // Sections end at 7, 14, ...; the castles take 21, 49, 77, 105, ...
    expect(slot(14), StageKind.trueFalse);
    expect(slot(28), StageKind.plurals);
    expect(slot(42), StageKind.plurals);
    expect(slot(56), StageKind.antonyms);
    expect(slot(70), StageKind.antonyms);
    expect(slot(84), StageKind.vault);
    expect(slot(98), StageKind.vault);
    expect(slot(105), StageKind.castle);
    // From the fourth kingdom the ordering and the spy join the turns:
    // plurals, antonyms, vault, ordering, spy, again.
    expect(slot(112), StageKind.ordering);
    expect(slot(140), StageKind.spy);
    expect(slot(168), StageKind.plurals);
    expect(slot(196), StageKind.antonyms);
    expect(slot(224), StageKind.vault);
  });

  test('Children never get the plurals; the true or false is not repeated', () {
    StageKind slot(int n) => JourneyStage(n, WarriorAge.child).kind;
    expect(slot(14), StageKind.trueFalse);
    expect(slot(28), StageKind.antonyms);
    expect(slot(42), StageKind.antonyms);
    expect(slot(56), StageKind.vault);
    expect(slot(70), StageKind.vault);
    // Antonyms, vault, ordering, spy, again.
    expect(slot(84), StageKind.ordering);
    expect(slot(98), StageKind.ordering);
    expect(slot(112), StageKind.spy);
    expect(slot(140), StageKind.antonyms);
    expect(slot(168), StageKind.vault);
    for (var n = 1; n <= 600; n++) {
      expect(slot(n), isNot(StageKind.plurals), reason: 'stage $n');
    }
  });

  test('Every castle is whole; the first has two hard questions', () {
    for (final age in WarriorAge.values) {
      for (final n in [21, 49, 77, 105, 133, 161]) {
        final stage = JourneyStage(n, age);
        expect(stage.stoneLevels.length, RaceMatch.stationCount);
        expect(stage.easyStones, greaterThanOrEqualTo(0));
      }
    }
    expect(JourneyStage(21, WarriorAge.adult).hardStones, 2);
    expect(
      JourneyStage(49, WarriorAge.adult).hardStones,
      greaterThan(JourneyStage(21, WarriorAge.adult).hardStones),
    );
    expect(
      JourneyStage(154, WarriorAge.child).hardStones,
      lessThan(JourneyStage(154, WarriorAge.adult).hardStones),
    );
  });

  test('Castle stars come from the score; one star is the stage win', () {
    final stage = JourneyStage(21, WarriorAge.adult);
    expect(stage.starsFor(stage.oneStar - 1), 0);
    expect(stage.starsFor(stage.oneStar), 1);
    expect(stage.starsFor(stage.twoStars), 2);
    expect(stage.starsFor(stage.maxPoints), 3);
  });

  test('A castle without easy stones opens medium at once', () {
    final stage = JourneyStage(154, WarriorAge.adult);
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
    await tester.pump(const Duration(seconds: 2));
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
  test(
    'The bundled files list loads even when Flutter already has it',
    () async {
      // The app loads the list at start-up; asking again must not hang.
      await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = await QuestionRepository.bundledAssets().timeout(
        const Duration(seconds: 5),
      );
      expect(assets, contains('assets/question_photos/giraffe.jpg'));
    },
  );

  test(
    'The first kingdom asks easy questions; medium ones fill a gap',
    () async {
      SharedPreferences.setMockInitialValues({});
      QuestionHistory.reset();
      final bank = _Bank([
        for (var i = 0; i < 4; i++) question(i, 1),
        for (var i = 10; i < 30; i++) question(i, 2),
        for (var i = 30; i < 40; i++) question(i, 3),
      ]);
      // Stage 16 is in the first kingdom's third section.
      final short = await pickStageQuestions(
        JourneyStage(16, WarriorAge.child),
        count: 6,
        repository: bank,
      );
      expect(short.where((q) => q.level == 1).length, 4);
      expect(short.every((q) => q.level! <= 2), isTrue);
      final easy = await pickStageQuestions(
        JourneyStage(16, WarriorAge.child),
        count: 3,
        repository: bank,
      );
      expect(easy.every((q) => q.level == 1), isTrue);
      // The second kingdom mixes harder ones in.
      final later = await pickStageQuestions(
        JourneyStage(30, WarriorAge.child),
        count: 30,
        repository: bank,
      );
      expect(later.any((q) => q.level != 1), isTrue);
    },
  );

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

  test('True or false skips questions that point at their choices', () {
    RaceQuestion q(String text, List<String> options) => RaceQuestion.fromJson({
      'id': '1',
      'question': text,
      'options': options,
      'correctOptionIndex': 0,
      'level': 1,
    });
    expect(
      isClaimQuestion(q('ما عاصمة فرنسا؟', ['باريس', 'روما', 'مدريد'])),
      isTrue,
    );
    expect(
      isClaimQuestion(q('ما العدد التالي: 2، 4، 8؟', ['16', '10', '12'])),
      isTrue,
    );
    expect(
      isClaimQuestion(
        q('أي العبارتين ترد أولًا في سورة الرحمن؟', [
          'أ',
          'ب',
          'تردان في الآية نفسها',
        ]),
      ),
      isFalse,
    );
    expect(
      isClaimQuestion(q('أي هذه المعالم بُني أولًا؟', ['أ', 'ب', 'ج'])),
      isFalse,
    );
    expect(
      isClaimQuestion(q('ما لون السماء؟', ['أزرق', 'أحمر', 'كلاهما'])),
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
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
  });

  testWidgets('Mystery picture: one hint is free, two cost a star', (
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
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(
        find.byKey(const ValueKey('mystery-option-0')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mystery-option-0')));
      await tester.pump(const Duration(milliseconds: 1700));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[2], 3);
  });

  testWidgets('Mystery picture: two wrong answers end the stage for a replay', (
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
    // Right, wrong, wrong: the stage ends there, with no star.
    for (final option in [0, 1, 1]) {
      final key = find.byKey(ValueKey('mystery-option-$option'));
      await tester.ensureVisible(key);
      await tester.pump();
      await tester.tap(key);
      await tester.pump(const Duration(milliseconds: 1700));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect(find.textContaining('أخطأت 2 مرات'), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[2], 0);
  });

  testWidgets('Mystery picture: one may miss two of five pictures', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    const stage = JourneyStage(99, WarriorAge.child);
    final bank = [
      for (var i = 0; i < 8; i++)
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
    // Wrong, wrong, then three right: it passes with one star.
    for (final option in [1, 1, 0, 0, 0]) {
      final key = find.byKey(ValueKey('mystery-option-$option'));
      await tester.ensureVisible(key);
      await tester.pump();
      await tester.tap(key);
      await tester.pump(const Duration(milliseconds: 1700));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.child))[98], 1);
  });

  testWidgets('Mystery picture: after two failed tries a tip comes first', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    GameIntro.enabled = true;
    addTearDown(() => GameIntro.enabled = false);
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
    Future<void> failOnce() async {
      await tester.pumpWidget(
        MaterialApp(
          home: MysteryPictureScreen(stage: stage, repository: _Bank(bank)),
        ),
      );
      await tester.pumpAndSettle();
      // The explanation of the game comes first (once), then the tip that
      // waits behind two failures; close each when it comes.
      if (find.byKey(const ValueKey('game-intro-go')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('game-intro-go')));
        await tester.pumpAndSettle();
      }
      if (find.byKey(const ValueKey('game-tip-go')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('game-tip-go')));
        await tester.pumpAndSettle();
      }
      for (var i = 0; i < 2; i++) {
        final key = find.byKey(const ValueKey('mystery-option-1'));
        await tester.ensureVisible(key);
        await tester.pump();
        await tester.tap(key);
        await tester.pump(const Duration(milliseconds: 1700));
      }
      await tester.pump(const Duration(seconds: 2));
    }

    // First and second try: no tip.
    await failOnce();
    expect(find.byKey(const ValueKey('game-tip-text')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await failOnce();
    await tester.pumpWidget(const SizedBox());
    // The third try opens with the tip.
    await tester.pumpWidget(
      MaterialApp(
        home: MysteryPictureScreen(stage: stage, repository: _Bank(bank)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-tip-text')), findsOneWidget);
    expect(find.textContaining('مرة واحدة'), findsOneWidget);
  });
}

void contentTests() {
  testWidgets('Spy: an innocent guard costs a star, the spy ends the round', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    const stage = JourneyStage(5, WarriorAge.adult);
    const set = SpySet('t', 'all', 1, ['أ', 'ب', 'ج'], 'س', 'السبب');
    await tester.pumpWidget(
      const MaterialApp(
        home: SpyScreen(stage: stage, sets: [set, set, set]),
      ),
    );
    await tester.pumpAndSettle();
    for (var round = 0; round < 3; round++) {
      final state = tester.state(find.byType(SpyScreen)) as dynamic;
      final spy = state.spyForTest as int;
      if (round == 0) {
        await tester.tap(find.byKey(ValueKey('spy-guard-${(spy + 1) % 4}')));
        await tester.pump();
        expect(find.text('❌ بريء'), findsOneWidget);
      }
      await tester.tap(find.byKey(ValueKey('spy-guard-$spy')));
      await tester.pump();
      expect(find.byKey(const ValueKey('spy-reason')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('spy-next')));
      await tester.tap(find.byKey(const ValueKey('spy-next')));
      // The guards of the last round walk off.
      await tester.pumpAndSettle();
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[4], 2);
  });

  test('Vault: numeric questions only; the range holds the code', () {
    RaceQuestion q(List<String> options) => RaceQuestion.fromJson({
      'id': '1',
      'question': 'كم؟',
      'options': options,
      'correctOptionIndex': 0,
      'level': 1,
    });
    expect(isVaultQuestion(q(['7', '8', '9'])), isTrue);
    expect(isVaultQuestion(q(['7', 'ثمانية', '9'])), isFalse);
    final random = Random(3);
    for (final code in [1, 7, 25, 90, 365, 1945, 42195]) {
      final (low, high, tries) = vaultRange(code, random);
      expect(low <= code && code <= high, isTrue, reason: '$code');
      expect(low, greaterThanOrEqualTo(0));
      expect(tries, 3);
      if (code > 10) {
        expect(pow(2, tries), lessThan(high - low), reason: 'not by halving');
      }
    }
  });

  testWidgets('Vault: a wrong code says bigger or smaller', (tester) async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    const stage = JourneyStage(11, WarriorAge.adult);
    final bank = [
      for (var i = 0; i < 3; i++)
        RaceQuestion.fromJson({
          'id': '$i',
          'question': 'كم عدد $i؟',
          'options': ['${20 + i}', '5', '9'],
          'correctOptionIndex': 0,
          'level': 2,
        }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: VaultScreen(stage: stage, repository: _Bank(bank)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vault-question')), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      final state = tester.state(find.byType(VaultScreen)) as dynamic;
      if (i == 0) {
        state.dialCodeForTest(1);
        await tester.pump();
        await tester.ensureVisible(find.byKey(const ValueKey('vault-try')));
        await tester.tap(find.byKey(const ValueKey('vault-try')));
        await tester.pump();
        expect(find.textContaining('الرمز أصغر'), findsOneWidget);
      }
      state.dialCodeForTest();
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('vault-try')));
      await tester.tap(find.byKey(const ValueKey('vault-try')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.byKey(const ValueKey('vault-next')));
      await tester.tap(find.byKey(const ValueKey('vault-next')));
      await tester.pump(const Duration(milliseconds: 600));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[10], 2);
  });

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
    final spies =
        jsonDecode(File('data/journey/spies.json').readAsStringSync()) as List;
    expect(spies.length, greaterThan(20));
    for (final s in spies) {
      expect((s['group'] as List).length, 3, reason: s['id'] as String);
      expect((s['group'] as List).contains(s['spy']), isFalse);
    }
    final sets = jsonDecode(
      File('data/journey/ordering.json').readAsStringSync(),
    ) as List;
    for (final s in sets) {
      expect((s['items'] as List).length, 4, reason: s['id'] as String);
    }
  });

  testWidgets('Ordering: the right order solves a set', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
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
      if (round == 0) {
        // Tap the cards in order; a second tap takes a number back.
        await tester.tap(find.byKey(const ValueKey('ordering-2')));
        await tester.pump();
        expect(find.text('1'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('ordering-2')));
        await tester.pump();
        expect(find.text('1'), findsNothing);
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.byKey(ValueKey('ordering-$i')));
          await tester.pump();
        }
      } else {
        final state = tester.state(find.byType(OrderingScreen)) as dynamic;
        state.solveForTest();
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('ordering-check')));
      await tester.pump(const Duration(milliseconds: 2300));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[3], 3);
  });

  testWidgets('Ordering: a hint puts the next card in place and costs stars', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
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
    for (var round = 0; round < 3; round++) {
      if (round < 2) {
        // A wrong first pick is cleared; then two hints place cards 1 and 2.
        await tester.tap(find.byKey(const ValueKey('ordering-3')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('ordering-hint')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('ordering-hint')));
        await tester.pump();
        // The placed cards stay; the hint button is used up.
        await tester.tap(find.byKey(const ValueKey('ordering-0')));
        await tester.pump();
        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        for (final i in [2, 3]) {
          await tester.tap(find.byKey(ValueKey('ordering-$i')));
          await tester.pump();
        }
      } else {
        final state = tester.state(find.byType(OrderingScreen)) as dynamic;
        state.solveForTest();
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('ordering-check')));
      await tester.pump(const Duration(milliseconds: 2300));
    }
    await tester.pump(const Duration(seconds: 2));
    // Three sets right, four hints: one star.
    expect((await JourneyProgress.load(WarriorAge.adult))[3], 1);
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
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect((await JourneyProgress.load(WarriorAge.adult))[4], 3);
  });

  test('A replayed stage brings sets the player has not played', () async {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
    final stage = JourneyStage(5, WarriorAge.child);
    final all = List.generate(12, (i) => i);
    final first = await pickFreshForStage(
      all,
      stage,
      5,
      (_) => 1,
      (i) => 'x$i',
    );
    final again = await pickFreshForStage(
      all,
      stage,
      5,
      (_) => 1,
      (i) => 'x$i',
    );
    expect(first.toSet().intersection(again.toSet()), isEmpty);
    // Harder sets stay out of the first sections.
    final mixed = await pickFreshForStage(
      all,
      stage,
      5,
      (i) => i < 6 ? 1 : 3,
      (i) => 'y$i',
    );
    expect(mixed.every((i) => i < 6), isTrue);
  });
}
