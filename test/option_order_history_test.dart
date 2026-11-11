import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

RaceQuestion q(String id, {int level = 1}) => RaceQuestion(
  id: id,
  text: 'سؤال $id',
  options: const ['أ', 'ب', 'ج'],
  answer: 0,
  number: int.parse(id),
  level: level,
);

void main() {
  test('option order is a stable permutation that varies by salt', () {
    final question = q('7');
    final orders = <String>{};
    for (var salt = 0; salt < 40; salt++) {
      final order = question.optionOrder(salt);
      expect(order.toSet(), {0, 1, 2});
      expect(question.optionOrder(salt), order);
      orders.add(order.join());
    }
    expect(orders.length, greaterThan(3));
  });

  test('correct answer is no longer biased to the first position', () {
    var first = 0;
    for (var id = 1; id <= 300; id++) {
      if (q('$id').optionOrder(12345).first == 0) first++;
    }
    expect(first, inInclusiveRange(70, 130));
  });

  test('online matches share option order through the seed', () {
    final a = RaceMatch([
      List.generate(5, (i) => q('${i + 1}')),
    ], optionSalt: 9);
    final b = RaceMatch([
      List.generate(5, (i) => q('${i + 1}')),
    ], optionSalt: 9);
    final question = a.banks[0].first;
    expect(
      question.optionOrder(a.optionSalt),
      question.optionOrder(b.optionSalt),
    );
  });

  test('unseen questions are chosen before ones from earlier matches', () {
    final bank = List.generate(6, (i) => q('${i + 1}'));
    final seen = bank.take(4).map((x) => x.normalizedText).toList();
    final shown = <String>[];
    final game = RaceMatch(
      [bank],
      seenBefore: seen,
      onQuestionShown: (x) => shown.add(x.id),
    );
    final candidates = game.selectionCandidates(1).map((x) => x.id).toSet();
    expect(candidates, {'5', '6'});
    expect(game.chooseLevel(1), isTrue);
    expect(shown, [game.current!.id]);
  });

  test('when all were seen, the longest-ago ones are preferred', () {
    final bank = List.generate(8, (i) => q('${i + 1}'));
    final seen = bank.reversed.map((x) => x.normalizedText).toList();
    final game = RaceMatch([bank], seenBefore: seen);
    expect(game.selectionCandidates(1).map((x) => x.id).toSet(), {'8', '7'});
  });

  test("picture questions can point at bundled photos directly", () {
    final photo = RaceQuestion.fromJson({
      "id": "900",
      "question": "ما اسم هذا المعلم؟",
      "options": ["أ", "ب", "ج"],
      "correctOptionIndex": 1,
      "flagUrl": "assets/question_photos/petra.jpg",
      "level": 2,
    });
    expect(photo.flagAsset, "assets/question_photos/petra.jpg");
    expect(photo.imageHeight, 180);
  });

  test("flags may share one prompt; each image is still its own question", () {
    final bank = File("data/adults_questions.json").readAsStringSync();
    final rows = (jsonDecode(bank) as List)
        .map((e) => RaceQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final flags = rows.where((x) => x.text == "لأي دولة هذا العلم؟").toList();
    expect(flags.length, greaterThan(20));
    expect(flags.map((x) => x.normalizedText).toSet().length, flags.length);
    expect(rows.map((x) => x.normalizedText).toSet().length, rows.length);
    expect(
      rows.any((x) => x.text.contains("من اللاعب الذي يظهر في الصورة")),
      isFalse,
    );
    expect(rows.where((x) => x.explanation != null).length, greaterThan(40));
  });

  test("eliminate removes one wrong option, once per match per player", () {
    final game = RaceMatch([
      [q("1"), q("2")],
      [q("3"), q("4")],
    ]);
    expect(game.canEliminate, isFalse);
    expect(game.chooseLevel(1), isTrue);
    final choice = game.eliminationChoice!;
    expect(choice, isNot(game.current!.answer));
    expect(game.eliminate(game.current!.answer), isFalse);
    expect(game.eliminate(choice), isTrue);
    expect(game.eliminated, choice);
    expect(game.canEliminate, isFalse);
    game.submit(game.current!.answer);
    game.nextTurn();
    expect(game.eliminated, isNull);
    expect(game.chooseLevel(1), isTrue);
    expect(game.canEliminate, isTrue, reason: "the other player still has it");
    game.submit(game.current!.answer);
    game.nextTurn();
    expect(game.chooseLevel(1), isTrue);
    expect(game.canEliminate, isFalse, reason: "used once already");
  });

  test("extra time is once per match per player, own question only", () {
    final game = RaceMatch([
      [q("1"), q("2")],
      [q("3"), q("4")],
    ]);
    expect(game.canExtend, isFalse);
    expect(game.chooseLevel(1), isTrue);
    expect(game.extendTime(), isTrue);
    expect(game.extendTime(), isFalse);
    game.submit(game.current!.answer);
    game.nextTurn();
    expect(game.chooseLevel(1), isTrue);
    expect(game.canExtend, isTrue, reason: "the other player still has it");
  });
}
