import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:castle_heroes/antonym_game.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/motion.dart';
import 'package:castle_heroes/plural_game.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<PluralWord> _plurals() => [
  for (final item in jsonDecode(
    File('data/journey/plurals.json').readAsStringSync(),
  ) as List)
    PluralWord.fromJson(Map<String, dynamic>.from(item as Map)),
];

List<PluralWord> _smalls() => [
  for (final item in jsonDecode(
    File('data/journey/diminutives.json').readAsStringSync(),
  ) as List)
    PluralWord.fromJson(Map<String, dynamic>.from(item as Map), small: true),
];

List<AntonymPair> _pairs() => [
  for (final item in jsonDecode(
    File('data/journey/antonyms.json').readAsStringSync(),
  ) as List)
    AntonymPair.fromJson(Map<String, dynamic>.from(item as Map)),
];

void main() {
  test('Plural content: whole, unique, and every plural can be built', () {
    final words = _plurals();
    expect(words.length, greaterThan(400));
    expect(words.map((w) => w.id).toSet().length, words.length);
    final random = Random(3);
    for (final word in words) {
      expect(word.plural, isNotEmpty);
      expect(word.plural, isNot(word.singular));
      expect(word.plural.length, lessThanOrEqualTo(8), reason: word.singular);
      final tiles = pluralTiles(word, random);
      for (final form in word.accepted) {
        final left = [...tiles];
        for (final letter in form.split('')) {
          expect(left.remove(letter), isTrue, reason: '${word.singular} $form');
        }
      }
      // The number of letters never tells the length of the answer.
      expect(tiles.length, pluralTileCount, reason: word.singular);
    }
    for (final age in WarriorAge.values) {
      expect(words.where((w) => w.fits(age)).length, greaterThan(250));
    }
  });

  test('Antonym content: pairs of one idea never make a trap together', () {
    final kids = _pairs().where((p) => p.age == 'child').toList();
    expect(kids.length, greaterThan(160));
    final bigs = kids.where((p) => p.group == 'g-كبير').toList();
    expect(bigs.length, 3, reason: 'big/small, bigger/smaller, grew/shrank');
    final random = Random(9);
    for (var round = 0; round < 300; round++) {
      final picked = [for (final p in bigs) p, kids[round % kids.length]];
      for (final q in buildAntonymQuestions(picked, kids, random)) {
        if (q.opposite) continue;
        final words = {q.first, q.second};
        expect(
          words.every((w) => bigs.any((p) => p.a == w || p.b == w)),
          isFalse,
          reason: '${q.first} ${q.second}',
        );
      }
    }
  });

  test('Antonym content: unique pairs, and traps are never real opposites', () {
    final pairs = _pairs();
    expect(pairs.map((p) => p.id).toSet().length, pairs.length);
    for (final age in WarriorAge.values) {
      final mine = pairs.where((p) => p.fits(age)).toList();
      expect(mine.length, greaterThan(100));
      final known = {
        for (final p in mine) ...['${p.a}|${p.b}', '${p.b}|${p.a}'],
      };
      for (var section = 28; section < 60; section++) {
        final stage = JourneyStage(section * 7 + 7, age);
        final picked = pickWordsForStage(
          mine,
          stage,
          5,
          (p) => p.level,
          firstSection: 28,
        );
        final questions = buildAntonymQuestions(picked, mine, Random(section));
        expect(questions.length, 5);
        expect(questions.where((q) => q.opposite).length, 3);
        for (final q in questions) {
          expect(
            known.contains('${q.first}|${q.second}'),
            q.opposite,
            reason: '${q.first} ${q.second}',
          );
        }
      }
    }
  });

  test('Diminutive content: whole, and every answer can be built', () {
    final words = _smalls();
    expect(words.length, greaterThan(400));
    expect(words.map((w) => w.id).toSet().length, words.length);
    final random = Random(5);
    for (final word in words) {
      expect(word.small, isTrue);
      expect(word.plural, isNot(word.singular), reason: word.singular);
      expect(word.plural.length, lessThanOrEqualTo(8), reason: word.singular);
      expect(RegExp(r'[ً-ْ]').hasMatch(word.accepted.join()), isFalse);
      final tiles = pluralTiles(word, random);
      expect(tiles.length, pluralTileCount, reason: word.singular);
      for (final form in word.accepted) {
        final left = [...tiles];
        for (final letter in form.split('')) {
          expect(left.remove(letter), isTrue, reason: '${word.singular} $form');
        }
      }
    }
    // Adults get few easy words, and every age has all three levels.
    final easyAdult = words.where((w) => w.age == 'adult' && w.level == 1);
    expect(easyAdult.length, lessThan(40));
    for (final age in WarriorAge.values) {
      for (final level in [1, 2, 3]) {
        expect(
          words.where((w) => w.fits(age) && w.level == level).length,
          greaterThan(20),
        );
      }
    }
  });

  testWidgets('Plural stage: three plurals, then three diminutives', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: PluralScreen(
          stage: JourneyStage(35, WarriorAge.adult),
          words: [
            for (var i = 0; i < 5; i++)
              PluralWord('p$i', 'all', 1, 'كلمة$i', 'كلمات$i', const []),
          ],
          smalls: [
            for (var i = 0; i < 5; i++)
              PluralWord(
                's$i',
                'all',
                1,
                'صغير$i',
                'صغيّر$i',
                const [],
                small: true,
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(PluralScreen)) as dynamic;
    expect((state.wordsForTest as List).length, 6);
    String ask() =>
        tester.widget<Text>(find.byKey(const ValueKey('plural-ask'))).data!;
    expect(ask(), 'ما جمع الكلمة؟');
    final kinds = [for (final w in state.wordsForTest as List) w.small];
    expect(kinds, [false, false, false, true, true, true]);
    for (var i = 0; i < 3; i++) {
      state.skipForTest();
      await tester.pump();
    }
    expect(ask(), 'ما تصغير الكلمة؟');
  });

  testWidgets('Plurals: no boxes tell the length; a card between the halves', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: PluralScreen(
          stage: JourneyStage(35, WarriorAge.adult),
          words: [
            for (var i = 0; i < 3; i++)
              PluralWord('p$i', 'all', 1, 'كلمة$i', 'كلمات$i', const []),
          ],
          smalls: [
            for (var i = 0; i < 3; i++)
              PluralWord(
                's$i',
                'all',
                1,
                'صغير$i',
                'صغيّر$i',
                const [],
                small: true,
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(PluralScreen)) as dynamic;
    String header() =>
        tester.widget<Text>(find.byKey(const ValueKey('plural-header'))).data!;
    expect(header(), contains('الجمع'));
    // Nothing to fill before the first letter is taken.
    expect(find.byKey(const ValueKey('plural-slot-0')), findsNothing);
    expect((state.tilesForTest as List).length, pluralTileCount);
    for (var i = 0; i < 3; i++) {
      final word = (state.wordsForTest as List)[i];
      state.typeForTest(word.plural);
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('plural-check')));
      await tester.tap(find.byKey(const ValueKey('plural-check')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('plural-next')));
      await tester.tap(find.byKey(const ValueKey('plural-next')));
      await tester.pump();
    }
    // The plurals are done: the card, not a word, comes next.
    expect(find.byKey(const ValueKey('plural-between')), findsOneWidget);
    expect(find.byKey(const ValueKey('plural-singular')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('plural-between-go')));
    await tester.pump();
    expect(find.byKey(const ValueKey('plural-between')), findsNothing);
    expect(header(), contains('التصغير'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('plural-ask'))).data,
      'ما تصغير الكلمة؟',
    );
  });

  testWidgets('Plurals: one try per word, a wrong one loses its points', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final words = [
      for (var i = 0; i < 3; i++)
        PluralWord('t$i', 'all', 1, 'جبل', 'جبال', const ['أجبال']),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: PluralScreen(
          stage: JourneyStage(112, WarriorAge.adult),
          words: words,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('plural-singular')), findsOneWidget);
    final state = tester.state(find.byType(PluralScreen)) as dynamic;
    for (var i = 0; i < 3; i++) {
      // The first word is built wrong: its points are lost at once.
      state.typeForTest(i == 0 ? 'جلب' : (i.isEven ? 'جبال' : 'أجبال'));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('plural-check')));
      await tester.tap(find.byKey(const ValueKey('plural-check')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('plural-next')));
      await tester.tap(find.byKey(const ValueKey('plural-next')));
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect(find.textContaining('ركّبت 2 من 3'), findsOneWidget);
  });

  testWidgets('Antonyms: right answers win, a late one is a mistake', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final pairs = [
      for (var i = 0; i < 40; i++)
        AntonymPair('a$i', 'all', 1, 'كلمة$i', 'ضد$i'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: AntonymScreen(
          stage: JourneyStage(203, WarriorAge.adult),
          pairs: pairs,
          seconds: 3,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    final state = tester.state(find.byType(AntonymScreen)) as dynamic;
    for (var i = 0; i < 5; i++) {
      final q = state.currentForTest as AntonymQuestion;
      if (i == 0) {
        // Let the time run out once.
        await tester.pump(const Duration(seconds: 4));
        expect(find.textContaining('انتهى الوقت'), findsOneWidget);
      } else {
        await tester.tap(
          find.byKey(ValueKey(q.opposite ? 'antonym-yes' : 'antonym-no')),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('stage-result')), findsOneWidget);
    expect(find.textContaining('أجبت صح عن 4 من 5'), findsOneWidget);
  });
  testWidgets('Plurals: a tapped letter flies to its slot and lands there', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final words = [PluralWord('t', 'all', 1, 'جبل', 'جبال', const [])];
    await tester.pumpWidget(
      MaterialApp(
        home: PluralScreen(
          stage: JourneyStage(112, WarriorAge.adult),
          words: words,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(PluralScreen)) as dynamic;
    final tiles = state.tilesForTest as List<String>;
    final first = tiles.indexOf('ج');
    await tester.tap(find.byKey(ValueKey('plural-tile-$first')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // In the air: the first slot is still empty and a flying letter shows.
    expect(find.byType(FlyingLetter), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plural-slot-0')),
        matching: find.text('ج'),
      ),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FlyingLetter), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('plural-slot-0')),
        matching: find.text('ج'),
      ),
      findsOneWidget,
    );
  });
}
