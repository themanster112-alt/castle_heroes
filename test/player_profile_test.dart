import 'package:castle_heroes/question_history.dart';
import 'package:castle_heroes/castle_character.dart';
import 'package:castle_heroes/main.dart';
import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/player_setup.dart';
import 'package:castle_heroes/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

RaceQuestion q(String id, {int level = 1, String category = 'العلوم'}) =>
    RaceQuestion(
      id: id,
      text: 'سؤال $id',
      options: const ['أ', 'ب', 'ج'],
      answer: 0,
      number: int.parse(id),
      level: level,
      category: category,
    );

/// Plays [answers] (true = correct) for the solo player.
RaceMatch solo(List<bool> answers, {List<RaceQuestion>? bank}) {
  final game = RaceMatch([
    bank ?? [for (var i = 1; i <= 40; i++) q('$i')],
  ]);
  for (final correct in answers) {
    expect(game.chooseLevel(1), isTrue);
    game.submit(
      correct ? game.current!.answer : (game.current!.answer + 1) % 3,
    );
    game.nextTurn();
  }
  return game;
}

BadgeDefinition badge(String id) => badges.firstWhere((b) => b.id == id);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    QuestionHistory.reset();
  });

  test('every badge has its image and a unique id', () {
    expect(badges.length, 21);
    expect(badges.map((b) => b.id).toSet().length, 21);
    for (final b in badges) {
      expect(b.asset, startsWith('assets/badges/'));
    }
  });

  test('streaks count every five in a row and reset on a mistake', () {
    final game = solo([
      ...List.filled(5, true),
      false,
      ...List.filled(10, true),
    ]);
    expect(game.bestStreak[0], 10);
    expect(game.streakFives[0], 3);
    final stats = PlayerStats()..addMatch(game, 0);
    expect(stats.correct, 15);
    expect(stats.wrong, 1);
    expect(badge('streak').times(stats), 3);
    expect(badge('streak').earned(stats), isTrue);
  });

  test(
    'a perfect solo win needs the winning score, no mistakes, no helpers',
    () {
      // 28 easy answers × 10 points = 280, the winning score.
      final game = solo(List.filled(28, true));
      expect(game.winner, 0);
      final stats = PlayerStats()..addMatch(game, 0);
      expect(stats.wins, 1);
      expect(stats.perfectWins, 1);
      expect(stats.noHelperWins, 1);
      expect(badge('first_win').earned(stats), isTrue);
      expect(badge('perfect').times(stats), 1);

      final unfinished = solo(List.filled(5, true));
      final other = PlayerStats()..addMatch(unfinished, 0);
      expect(other.wins, 0, reason: 'solo needs the winning score to win');
    },
  );

  test('one-time badges show progress until the target', () {
    final stats = PlayerStats()..correct = 312;
    expect(badge('learner').earned(stats), isTrue);
    expect(badge('scholar').earned(stats), isFalse);
    expect(badge('scholar').value(stats), 312);
    expect(badge('scholar').times(stats), 0);
    stats.correct = 500;
    expect(badge('scholar').times(stats), 1);
  });

  test('topics, helpers and steals feed explorer, trickster and thief', () {
    final game = RaceMatch([
      [q('1', category: 'العلوم'), q('2', category: 'الجغرافيا')],
      [q('3'), q('4')],
    ]);
    game.scores[1] = 60; // the second player can steal
    expect(game.chooseLevel(1), isTrue);
    expect(game.extendTime(), isTrue);
    game.submit((game.current!.answer + 1) % 3);
    expect(game.lootPending, isTrue);
    expect(game.stealLoot(game.current!.answer), isTrue);
    expect(game.steals[1], 1);
    final stats = PlayerStats()..addMatch(game, 1);
    expect(stats.helpersTried, {'loot'});
    expect(stats.steals, 1);
    expect(badge('thief').times(stats), 0, reason: 'needs 5 steals');
    stats.steals = 10;
    expect(badge('thief').times(stats), 2);
    final first = PlayerStats()..addMatch(game, 0);
    expect(first.helpersTried, {'extend'});
  });

  test('awards list only badges whose count went up', () {
    final stats = PlayerStats()..wins = 1;
    final before = badgeCounts(stats);
    stats
      ..wins = 2
      ..streakFives = 1;
    final awards = newBadges(before, stats);
    expect(awards.map((a) => a.badge.id), ['streak']);
  });

  test(
    'profile survives a save and load, and online matches count once',
    () async {
      await ProfileStore.adopt(
        'ليان',
        WarriorAge.child,
        CastleCharacter.knightGirl,
      );
      await ProfileStore.adopt(
        'غيرها',
        WarriorAge.adult,
        CastleCharacter.scout,
      );
      var profile = await ProfileStore.load();
      expect(profile.name, 'ليان', reason: 'adopt never overwrites');
      expect(profile.age, WarriorAge.child);
      expect(profile.character, CastleCharacter.knightGirl);

      final game = solo(List.filled(28, true));
      final awards = await ProfileStore.recordMatch(
        game,
        0,
        matchKey: '12345-7',
      );
      expect(
        awards.map((a) => a.badge.id),
        containsAll(['first_win', 'perfect']),
      );
      expect(
        await ProfileStore.recordMatch(game, 0, matchKey: '12345-7'),
        isEmpty,
      );
      profile = await ProfileStore.load();
      expect(profile.stats.matches, 1);
      expect(profile.stats.onlineWins, 1);
    },
  );

  testWidgets("profile screen fits a narrow phone with all 21 badges", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await tester.pumpAndSettle();
    expect(
      find.text("حفظ"),
      findsOneWidget,
      reason: "no profile yet: edit form",
    );
    expect(tester.takeException(), isNull);

    final profile = PlayerProfile(name: "ليان", age: WarriorAge.child)
      ..stats.wins = 3
      ..stats.perfectWins = 2
      ..stats.correct = 120;
    await ProfileStore.save(profile);
    await tester.pumpWidget(
      const MaterialApp(home: ProfileScreen(key: ValueKey(2))),
    );
    await tester.pumpAndSettle();
    expect(find.text("ليان"), findsOneWidget);
    expect(find.byType(BadgeTile), findsNWidgets(21));
    expect(find.text("×2"), findsOneWidget);
    expect(find.text("الأوسمة (3 من 21)"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    "map badges: gold first, then silver, then bronze; most earned first",
    () {
      final stats = PlayerStats()
        ..wins =
            1 // first_win (bronze)
        ..streakFives =
            4 // streak (silver) ×4
        ..steals =
            5 // thief (silver) ×1
        ..perfectWins = 1; // perfect (gold)
      expect(rankedBadges(stats), ["perfect", "streak", "thief", "first_win"]);
    },
  );

  testWidgets("saved name fills the chosen team and only one team at a time", (
    tester,
  ) async {
    await ProfileStore.save(
      PlayerProfile(
        name: "ليان",
        age: WarriorAge.child,
        character: CastleCharacter.scout,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: TeamSetupScreen(initialMode: ChallengeMode.local),
      ),
    );
    await tester.pumpAndSettle();
    // Red is open first; blue is a one-line bar until tapped.
    expect(find.byType(WarriorSetupCard), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("team-bar-blue")));
    await tester.pump();
    expect(find.byKey(const ValueKey("team-bar-red")), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey("use-saved-blue")));
    await tester.pump();
    var card = tester.widget<WarriorSetupCard>(find.byType(WarriorSetupCard));
    expect(card.controller.text, "ليان");
    expect(card.young, isTrue);
    // The saved player keeps the character from "ملفي الشخصي" (no picker).
    expect(card.character, isNull);
    await tester.tap(find.byKey(const ValueKey("team-bar-red")));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("use-saved-red")));
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    card = tester.widget<WarriorSetupCard>(find.byType(WarriorSetupCard));
    expect(card.controller.text, "ليان");
    await tester.tap(find.byKey(const ValueKey("team-bar-blue")));
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
      reason: "only one side owns the badges",
    );
  });
  test('cloud merge keeps the larger counters and never doubles', () {
    final phone = PlayerStats()
      ..wins = 3
      ..correct = 40
      ..topics.add('علوم')
      ..topicCorrect['علوم'] = 5;
    final cloud = PlayerStats()
      ..wins = 5
      ..correct = 10
      ..topics.add('تاريخ')
      ..topicCorrect['علوم'] = 2
      ..topicCorrect['تاريخ'] = 4;
    phone.merge(cloud);
    expect(phone.wins, 5);
    expect(phone.correct, 40);
    expect(phone.topics, {'علوم', 'تاريخ'});
    expect(phone.topicCorrect, {'علوم': 5, 'تاريخ': 4});
    phone.merge(cloud);
    expect(phone.wins, 5, reason: 'syncing twice changes nothing');
  });
}
