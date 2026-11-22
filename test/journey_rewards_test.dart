import 'package:castle_heroes/castle_character.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/title_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('The castle gate asks for 8 stars, one more each castle, up to 12', () {
    expect(JourneyProgress.gateStars(6), 8);
    expect(JourneyProgress.gateStars(12), 9);
    expect(JourneyProgress.gateStars(30), 12);
    expect(JourneyProgress.gateStars(60), 12);

    // Five games done with one star each: the castle stays closed.
    final low = [1, 1, 1, 1, 1];
    expect(JourneyProgress.stageOpen(low, 5), isTrue);
    expect(JourneyProgress.gateEarned(low, 6), 5);
    expect(JourneyProgress.stageOpen(low, 6), isFalse);

    // Eight stars open it; the next castle's games open after the castle.
    final enough = [3, 2, 1, 1, 1];
    expect(JourneyProgress.stageOpen(enough, 6), isTrue);
    expect(JourneyProgress.stageOpen([...enough, 1], 7), isTrue);
  });

  test('Titles grow with the journey stars', () {
    expect(journeyTitle(0), 'حارس القلعة');
    expect(journeyTitle(30), 'فارس القلعة');
    expect(journeyTitle(299), 'أمير القلعة');
    expect(journeyTitle(300), contains('ملك'));
  });

  test('The rank of the title travels online inside the badges list', () {
    expect(journeyRank(0), 0);
    expect(journeyRank(90), 2);
    expect(journeyRank(500), 4);
    expect(rankTitle(4), 'ملك القلعة');
    final sent = withRank([for (var i = 0; i < 12; i++) 'b$i'], 3);
    expect(sent.length, 12, reason: 'the room allows at most 12 badges');
    expect(rankIn(sent), 3);
    expect(withoutRank(sent), isNot(contains('rank_3')));
    expect(rankIn(['first_win']), isNull);
  });

  testWidgets('The picture sits in the frame of the title', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TitledPortrait(
            character: CastleCharacter.archer,
            rank: 1,
            size: 80,
          ),
        ),
      ),
    );
    expect(find.text('فارس القلعة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Journey totals give badges once, and only grow', () async {
    SharedPreferences.setMockInitialValues({});
    // Castle 1: memory 3★, …, spy 1★, castle 2★; castle 2: vault 3★.
    final stars = [3, 3, 3, 3, 1, 2, 3, 3, 3, 3, 3, 1];
    var awards = await JourneyProgress.recordBadges(WarriorAge.adult, stars);
    final ids = awards.map((a) => a.badge.id).toSet();
    expect(ids, contains('castle_conqueror'));
    final profile = await ProfileStore.load();
    expect(profile.stats.journeyStars, 31);
    expect(profile.stats.journeyCastles, 2);
    expect(profile.stats.memoryPerfect, 2);
    expect(profile.stats.spiesCaught, 5);
    expect(profile.stats.vaultsPerfect, 1);

    awards = await JourneyProgress.recordBadges(WarriorAge.adult, stars);
    expect(awards, isEmpty, reason: 'the same progress gives nothing twice');
    await JourneyProgress.recordBadges(WarriorAge.adult, [1]);
    expect((await ProfileStore.load()).stats.journeyStars, 31);
  });
}
