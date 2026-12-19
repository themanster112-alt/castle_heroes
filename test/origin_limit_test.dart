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
  test('A match asks few "which country is this company" questions, apart', () {
    final banks = [load('children_questions'), load('adults_questions')];
    expect(banks[0].where((q) => q.isOrigin).length, greaterThan(10));
    for (var seed = 0; seed < 25; seed++) {
      final game = RaceMatch(
        [List.of(banks[0]), List.of(banks[1])],
        random: Random(seed),
        castle: true,
      );
      var guard = 0;
      while (!game.finished && guard++ < 40) {
        final stone = [
          for (var s = 1; s <= RaceMatch.stationCount; s++)
            if (game.canChooseStone(s)) s,
        ];
        if (stone.isEmpty) break;
        game.chooseStone(stone.first);
        game.submit(game.current!.answer);
        game.nextTurn();
      }
      final history = game.originHistory;
      expect(history.length, greaterThan(10));
      expect(
        history.where((o) => o).length,
        lessThanOrEqualTo(RaceMatch.originMostPerMatch),
        reason: 'seed $seed',
      );
      final at = [
        for (var i = 0; i < history.length; i++)
          if (history[i]) i,
      ];
      for (var i = 1; i < at.length; i++) {
        expect(at[i] - at[i - 1], greaterThan(RaceMatch.originGap));
      }
    }
  });
}
