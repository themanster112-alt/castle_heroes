import 'package:castle_heroes/daily_challenge.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final saturday = DailyChallenge.dayNumber(DateTime(2026, 11, 21));

  test('Each weekday has its game, Friday is the castle', () {
    expect(DateTime(2026, 11, 21).weekday, DateTime.saturday);
    expect(DailyChallenge.kindOf(saturday), StageKind.memory);
    expect(DailyChallenge.kindOf(saturday + 1), StageKind.spy);
    expect(DailyChallenge.kindOf(saturday + 2), StageKind.trueFalse);
    expect(DailyChallenge.kindOf(saturday + 3), StageKind.eagleEye);
    expect(DailyChallenge.kindOf(saturday + 4), StageKind.plurals);
    // Children have no plurals: the antonyms take Wednesday.
    expect(
      DailyChallenge.kindOf(saturday + 4, WarriorAge.child),
      StageKind.antonyms,
    );
    expect(
      DailyChallenge.stageOf(saturday + 4, WarriorAge.child).kind,
      StageKind.antonyms,
    );
    expect(
      {
        DailyChallenge.kindOf(saturday + 5),
        DailyChallenge.kindOf(saturday + 12),
      },
      {StageKind.ordering, StageKind.message},
    );
    expect(DailyChallenge.kindOf(saturday + 6), StageKind.castle);
    for (var day = saturday; day < saturday + 14; day++) {
      final stage = DailyChallenge.stageOf(day, WarriorAge.adult);
      expect(stage.kind, DailyChallenge.kindOf(day), reason: 'day $day');
      expect(stage.daily, isTrue);
    }
    // Same day, same dice for everyone.
    final a = DailyChallenge.stageOf(saturday, WarriorAge.child).random;
    final b = DailyChallenge.stageOf(saturday, WarriorAge.child).random;
    expect(a.nextInt(1000), b.nextInt(1000));
  });

  test(
    'Only the first try counts; Friday doubles; stars reach the title',
    () async {
      SharedPreferences.setMockInitialValues({});
      final sat = DailyChallenge.stageOf(saturday, WarriorAge.adult);
      expect(await DailyChallenge.record(sat, 2), 2);
      expect(await DailyChallenge.record(sat, 3), 2);
      final fri = DailyChallenge.stageOf(saturday + 6, WarriorAge.adult);
      expect(await JourneyProgress.record(fri, 3), 6);
      expect(await DailyChallenge.totalStars(WarriorAge.adult), 8);
      expect(await JourneyProgress.load(WarriorAge.adult), isEmpty);
      await JourneyProgress.recordBadges(WarriorAge.adult, [3]);
      expect((await ProfileStore.load()).stats.journeyStars, 11);
    },
  );

  test('The streak forgives one missed day a week', () {
    final today = saturday + 13;
    expect(DailyChallenge.streak([], today), 0);
    expect(DailyChallenge.streak([today - 1, today - 2], today), 2);
    expect(DailyChallenge.streak([today, today - 1], today), 2);
    // One gap is forgiven, two in a row are not.
    expect(DailyChallenge.streak([today, today - 2, today - 3], today), 3);
    expect(DailyChallenge.streak([today, today - 3], today), 1);
    // A second gap in the same week ends it.
    expect(DailyChallenge.streak([today, today - 2, today - 4], today), 2);
  });

  testWidgets('The daily screen shows the game and the result', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final day = DateTime(2026, 11, 22, 10);
    await tester.pumpWidget(
      MaterialApp(
        home: DailyChallengeScreen(age: WarriorAge.child, now: day),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(StageKind.spy.title), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-play')), findsOneWidget);
    await DailyChallenge.record(
      DailyChallenge.stageOf(saturday + 1, WarriorAge.child),
      3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DailyChallengeScreen(
          key: const ValueKey('again'),
          age: WarriorAge.child,
          now: day,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('daily-result')), findsOneWidget);
    expect(find.textContaining('🔥 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
