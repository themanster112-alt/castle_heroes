import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/race_game.dart';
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
  test('Every stage is a whole castle; hard questions grow slowly', () {
    for (final age in WarriorAge.values) {
      for (var n = 1; n <= journeyStages; n++) {
        final stage = JourneyStage(n, age);
        expect(stage.stoneLevels.length, RaceMatch.stationCount);
        expect(stage.easyStones, greaterThanOrEqualTo(0));
      }
    }
    // The first kingdom: no hard question at first, two in its last stage.
    expect(JourneyStage(1, WarriorAge.adult).hardStones, 0);
    expect(JourneyStage(6, WarriorAge.adult).hardStones, 2);
    expect(JourneyStage(6, WarriorAge.adult).guardian, isTrue);
    // Children meet fewer hard questions.
    expect(
      JourneyStage(30, WarriorAge.child).hardStones,
      lessThan(JourneyStage(30, WarriorAge.adult).hardStones),
    );
  });

  test('Stars come from the score; one star is the stage win', () {
    final stage = JourneyStage(1, WarriorAge.adult);
    expect(stage.starsFor(stage.oneStar - 1), 0);
    expect(stage.starsFor(stage.oneStar), 1);
    expect(stage.starsFor(stage.twoStars), 2);
    expect(stage.starsFor(stage.maxPoints), 3);
  });

  test('A castle without easy stones opens medium at once', () {
    final stage = JourneyStage(30, WarriorAge.adult);
    expect(stage.easyStones, 0);
    final bank = [
      for (var i = 0; i < 60; i++) question(i, i % 3 + 1),
    ];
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
    expect(JourneyProgress.stageOpen(await JourneyProgress.load(WarriorAge.child), 2), isFalse);
    await JourneyProgress.record(first, 2);
    await JourneyProgress.record(first, 1);
    final stars = await JourneyProgress.load(WarriorAge.child);
    expect(stars.first, 2);
    expect(JourneyProgress.stageOpen(stars, 2), isTrue);
    expect(JourneyProgress.kingdomOpen(stars, 1), isFalse);
    // Adults keep their own journey.
    expect((await JourneyProgress.load(WarriorAge.adult)).first, 0);
  });
}
