import 'package:castle_heroes/castle_character.dart';
import 'package:castle_heroes/daily_challenge.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/memory_game.dart';
import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/title_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  heroTests();
  test('Walls close every section; the castle gate ends the kingdom', () {
    // Kingdoms of 21, then 28 stages.
    expect([for (var k = 0; k < 4; k++) kingdomStart(k)], [1, 22, 50, 78]);
    expect(
      [
        for (var n = 1; n <= 120; n++)
          if (JourneyProgress.isCastle(n)) n,
      ],
      [21, 49, 77, 105],
    );
    expect(
      [
        for (var n = 1; n <= 50; n++)
          if (JourneyProgress.isWall(n)) n,
      ],
      [8, 15, 29, 36, 43],
      reason: 'no wall at the start of a kingdom',
    );
    expect(JourneyProgress.gateStars(8), 13);
    expect(JourneyProgress.gateStars(36), 14);
    expect(JourneyProgress.gateStars(701), 17);
    expect(JourneyProgress.gateStars(21), 12);
    expect(JourneyProgress.gateStars(49), 13);
    expect(JourneyProgress.gateStars(5), 0);

    // Seven stages with one star each: the wall stays closed.
    final low = List.filled(7, 1);
    expect(JourneyProgress.stageOpen(low, 7), isTrue);
    expect(JourneyProgress.gateEarned(low, 8), 7);
    expect(JourneyProgress.stageOpen(low, 8), isFalse);
    // Helper stars spent at the wall make up the rest.
    expect(JourneyProgress.stageOpen(low, 8, {8: 6}), isTrue);
    expect(JourneyProgress.stageOpen(low, 8, {8: 5}), isFalse);

    // Thirteen stars open it.
    final enough = [3, 3, 2, 2, 1, 1, 1];
    expect(JourneyProgress.stageOpen(enough, 8), isTrue);

    // The castle counts the six games of its section.
    final kingdom = [...List.filled(14, 3), 2, 2, 1, 1, 1, 1];
    expect(JourneyProgress.gateEarned(kingdom, 21), 8);
    expect(JourneyProgress.stageOpen(kingdom, 21), isFalse);
    kingdom[14] = 3;
    kingdom[15] = 3;
    expect(JourneyProgress.stageOpen(kingdom, 21), isFalse);
    kingdom[16] = 3;
    kingdom[17] = 2;
    expect(JourneyProgress.stageOpen(kingdom, 21), isTrue);
    expect(JourneyProgress.stageOpen([...kingdom, 1], 22), isTrue);
  });

  test('Helper stars come from the daily challenge and are spent', () async {
    SharedPreferences.setMockInitialValues({
      'daily_stars_v1_child':
          '{"100":3,"101":3,"102":3,"103":3,"104":6,"105":3,"106":3}',
    });
    expect(await JourneyProgress.helpersLeft(WarriorAge.child), 2);
    await JourneyProgress.spendHelpers(WarriorAge.child, 8, 1);
    expect(await JourneyProgress.helpers(WarriorAge.child), {8: 1});
    expect(await JourneyProgress.helpersLeft(WarriorAge.child), 1);
    expect(await JourneyProgress.helpersLeft(WarriorAge.adult), 0);
  });

  test('Titles grow with the journey stars', () {
    expect(journeyTitle(0), 'حارس القلعة');
    expect(journeyTitle(75), 'فارس القلعة');
    expect(journeyTitle(749), 'أمير القلعة');
    expect(journeyTitle(750), contains('ملك'));
  });

  test('The rank of the title travels online inside the badges list', () {
    expect(journeyRank(0), 0);
    expect(journeyRank(225), 2);
    expect(journeyRank(900), 4);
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
    // Two perfect memories, a spy caught, a perfect vault and the castle.
    // The vault comes from the fourth kingdom (stage 84), the spy from the sixth (stage 140).
    final stars = List.filled(322, 0)
      ..[0] = 3
      ..[7] = 3
      ..[139] = 1
      ..[83] = 3
      ..[20] = 2;
    var awards = await JourneyProgress.recordBadges(WarriorAge.adult, stars);
    final ids = awards.map((a) => a.badge.id).toSet();
    expect(ids, contains('castle_conqueror'));
    final profile = await ProfileStore.load();
    expect(profile.stats.journeyStars, 12);
    expect(profile.stats.journeyCastles, 1);
    expect(profile.stats.memoryPerfect, 2);
    expect(profile.stats.spiesCaught, 5);
    expect(profile.stats.vaultsPerfect, 1);

    awards = await JourneyProgress.recordBadges(WarriorAge.adult, stars);
    expect(awards, isEmpty, reason: 'the same progress gives nothing twice');
    await JourneyProgress.recordBadges(WarriorAge.adult, [1]);
    expect((await ProfileStore.load()).stats.journeyStars, 12);
  });
}

void heroTests() {
  test('Each title opens a boy and a girl; old characters stay on cards', () {
    final heroes = CastleCharacter.heroes;
    expect(heroes.length, 10);
    expect(heroes[4], CastleCharacter.commander);
    expect(CastleCharacter.commanderGirl.stars, 225);
    expect(heroes.where((c) => c.openWith(0)), [
      CastleCharacter.guardian,
      CastleCharacter.guardianGirl,
    ]);
    expect(CastleCharacter.knightGirl.stars, 75);
    expect(CastleCharacter.queen.openWith(749), isFalse);
    expect(CastleCharacter.queen.openWith(750), isTrue);
    expect(CastleCharacter.archer.current, CastleCharacter.guardianGirl);
    expect(CastleCharacter.scholar.current, CastleCharacter.guardian);
    // Rooms only take 0..3; the hero rides in the badges list.
    expect(CastleCharacter.princess.onlineIndex, inInclusiveRange(0, 3));
    final sent = withRank(
      [for (var i = 0; i < 12; i++) 'b$i'],
      3,
      character: CastleCharacter.princess,
    );
    expect(sent.length, 12);
    expect(lookIn(sent), CastleCharacter.princess);
    expect(withoutRank(sent).any((id) => id.startsWith('look_')), isFalse);
  });

  test('All hero pictures are bundled', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(memoryFaces.length, greaterThanOrEqualTo(8), reason: '16 cards');
    for (final face in memoryFaces) {
      expect(face, startsWith('assets/characters/'));
      expect((await rootBundle.load(face)).lengthInBytes, greaterThan(0));
    }
  });

  test(
    'A journey from another device merges in, keeping the larger values',
    () async {
      SharedPreferences.setMockInitialValues({
        'journey_stars_v2_child': '[3,1,0]',
        'daily_stars_v1_child': '{"100":2}',
        'journey_helpers_v1_child': '{"8":1}',
      });
      final changed = await JourneyProgress.merge(WarriorAge.child, {
        'j': [1, 3, 2, 1],
        'd': {'100': 1, '101': 3},
        'h': {'8': 2},
      });
      expect(changed, isTrue);
      expect(await JourneyProgress.load(WarriorAge.child), [3, 3, 2, 1]);
      expect(await DailyChallenge.load(WarriorAge.child), {100: 2, 101: 3});
      expect(await JourneyProgress.helpers(WarriorAge.child), {8: 2});
      final snap = await JourneyProgress.snapshot(WarriorAge.child);
      expect(await JourneyProgress.merge(WarriorAge.child, snap), isFalse);
    },
  );

  test('A new title dresses the hero at once, boy or girl as chosen', () async {
    SharedPreferences.setMockInitialValues({});
    final start = await ProfileStore.load();
    start.character = CastleCharacter.guardianGirl;
    await ProfileStore.save(start);
    await ProfileStore.recordJourney(
      stars: 80,
      castles: 0,
      memoryPerfect: 0,
      spiesCaught: 0,
      vaultsPerfect: 0,
    );
    expect((await ProfileStore.load()).character, CastleCharacter.knightGirl);
    // No new title: the player's own choice stays.
    final chosen = await ProfileStore.load();
    chosen.character = CastleCharacter.guardian;
    await ProfileStore.save(chosen);
    await ProfileStore.recordJourney(
      stars: 85,
      castles: 0,
      memoryPerfect: 0,
      spiesCaught: 0,
      vaultsPerfect: 0,
    );
    expect((await ProfileStore.load()).character, CastleCharacter.guardian);
  });
}
