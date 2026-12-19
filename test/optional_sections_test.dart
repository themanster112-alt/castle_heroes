import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

List<RaceQuestion> load(String name) =>
    (jsonDecode(File('data/$name.json').readAsStringSync()) as List)
        .map((q) => RaceQuestion.fromJson(Map<String, dynamic>.from(q)))
        .toList();

void main() {
  test('Brands and cars are not forced into every match', () {
    final banks = [load('children_questions'), load('adults_questions')];
    var withBoth = 0, total = 0, shares = 0, picks = 0;
    for (var seed = 0; seed < 60; seed++) {
      final game = RaceMatch(
        [List.of(banks[0]), List.of(banks[1])],
        random: Random(seed),
        castle: true,
      );
      var guard = 0;
      while (!game.finished && guard++ < 40) {
        final stones = [
          for (var s = 1; s <= RaceMatch.stationCount; s++)
            if (game.canChooseStone(s)) s,
        ];
        if (stones.isEmpty) break;
        game.chooseStone(stones.first);
        game.submit(game.current!.answer);
        game.nextTurn();
      }
      final optional = game.categoryHistory
          .where(RaceMatch.optionalCategories.contains)
          .length;
      total++;
      if (game.categoryHistory.toSet().containsAll(
        RaceMatch.optionalCategories,
      )) {
        withBoth++;
      }
      shares += optional;
      picks += game.categoryHistory.length;
    }
    // About one in fourteen would be the forced share; chance gives less.
    expect(shares / picks, lessThan(2 / 14));
    expect(withBoth, lessThan(total));
  });
}
