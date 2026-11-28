import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

RaceQuestion q(int id, int level) => RaceQuestion(
  id: '$id',
  text: 'سؤال $id',
  options: const ['صحيح', 'ب', 'ج'],
  answer: 0,
  number: id,
  level: level,
);

/// Plenty of questions at every level, so only the stones limit play.
List<RaceQuestion> bank([int offset = 0]) => [
  for (var i = 1; i <= 60; i++) q(offset + i, 1 + i % 3),
];

void main() {
  cannonOfferTests();
  surrenderTests();
  test('each stone is played once and its result is remembered', () {
    final game = RaceMatch([bank()], castle: true);
    expect(game.chooseStone(2), isTrue);
    game.submit(game.current!.answer);
    game.nextTurn();
    expect(game.usedStones[0], [2]);
    expect(game.stoneResults[0][2], isTrue);
    expect(game.canChooseStone(2), isFalse, reason: 'one time only');
    expect(game.chooseStone(2), isFalse);

    expect(game.chooseStone(4), isTrue, reason: 'medium opens after 1 easy');
    game.submit((game.current!.answer + 1) % 3);
    game.nextTurn();
    expect(game.stoneResults[0][4], isFalse, reason: 'a wrong stone cracks');
  });

  test('hard opens after three medium stones, even when they timed out', () {
    final game = RaceMatch([bank()], castle: true);
    game.chooseStone(1);
    game.timeOut();
    game.nextTurn();
    expect(game.levelUnlocked(2), isTrue, reason: 'a timeout still opens');
    for (final stone in [4, 5]) {
      game.chooseStone(stone);
      game.timeOut();
      game.nextTurn();
    }
    expect(game.canChooseStone(10), isFalse);
    game.chooseStone(6);
    game.timeOut();
    game.nextTurn();
    expect(game.canChooseStone(10), isTrue);
    expect(game.stoneResults[0][6], isFalse);
  });

  test('the match ends when all 14 stones are played; higher score wins', () {
    final game = RaceMatch([bank(), bank(100)], castle: true);
    const order = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];
    for (var turn = 0; turn < 28; turn++) {
      expect(game.finished, isFalse);
      final lane = game.team;
      expect(game.chooseStone(order[turn ~/ 2]), isTrue);
      // Blue answers everything; red misses the hard stones.
      final right = lane == 0 || game.chosenLevel != 3;
      game.submit(
        right ? game.current!.answer : (game.current!.answer + 1) % 3,
      );
      if (game.lootPending) game.declineLoot();
      if (!game.finished) game.nextTurn();
    }
    expect(game.finished, isTrue);
    expect(game.winner, isNull, reason: 'no early finish at 280');
    expect(game.usedStones.every((stones) => stones.length == 14), isTrue);
    expect(game.resultWinner, 0);
  });

  test('a player out of stones is skipped while the other continues', () {
    final game = RaceMatch([bank(), bank(100)], castle: true);
    for (final stone in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]) {
      game.chooseStone(stone);
      game.submit(game.current!.answer);
      game.nextTurn(); // red's turn: red passes on purpose by playing too
      game.chooseStone(stone);
      game.timeOut();
      if (stone < 14) game.nextTurn();
    }
    expect(game.finished, isTrue);
    expect(game.scores[0], greaterThan(game.scores[1]));
  });

  test('solo castle is won from 200 points', () {
    final game = RaceMatch([bank()], castle: true);
    for (var stone = 1; stone <= 14; stone++) {
      expect(game.chooseStone(stone), isTrue);
      game.submit(game.current!.answer);
      game.nextTurn();
    }
    // 3×10 + 6×20 + 5×30 = 300 (+10 surprise).
    expect(game.finished, isTrue);
    expect(game.scores[0], greaterThanOrEqualTo(300));
    expect(game.resultWinner, 0);

    final weak = RaceMatch([bank()], castle: true);
    for (var stone = 1; stone <= 14; stone++) {
      weak.chooseStone(stone);
      if (stone <= 9) {
        weak.submit(weak.current!.answer); // 150 points
      } else {
        weak.timeOut();
      }
      weak.nextTurn();
    }
    expect(weak.finished, isTrue);
    expect(weak.resultWinner, isNull, reason: 'below 200 is not conquered');
  });

  /// Both players play all 14 pieces with the same answers: a tie.
  RaceMatch tied() {
    final game = RaceMatch([bank(), bank(100)], castle: true, tiebreak: true);
    for (var stone = 1; stone <= 14; stone++) {
      for (var lane = 0; lane < 2; lane++) {
        game.chooseStone(stone);
        game.submit(game.current!.answer);
        game.nextTurn();
      }
    }
    return game;
  }

  test('a tie after every piece goes to the tiebreak, not a draw', () {
    final game = tied();
    expect(game.scores[0], game.scores[1]);
    expect(game.inTiebreak, isTrue);
    expect(game.finished, isFalse);
    expect(game.armCannon(), isFalse, reason: 'no cannon in the tiebreak');
    // Blue right, red wrong: blue wins the castle after the round.
    expect(game.chooseTiebreak(), isTrue);
    expect(game.chosenLevel, 3);
    game.submit(game.current!.answer);
    expect(game.finished, isFalse, reason: 'red still answers this round');
    game.nextTurn();
    expect(game.chooseTiebreak(), isTrue);
    game.submit((game.current!.answer + 1) % 3);
    expect(game.lootPending, isFalse, reason: 'no loot in the tiebreak');
    expect(game.finished, isTrue);
    expect(game.resultWinner, 0);
  });

  test('a tied last piece answered wrong is not a tiebreak answer', () {
    // The online match of 2026-11-27 stuck here: the last piece counted as
    // half a tiebreak round, so one tiebreak answer "ended" it.
    final game = RaceMatch([bank(), bank(100)], castle: true, tiebreak: true);
    // The same surprise stone for both, so the scores stay tied.
    game.surpriseStones[0] = game.surpriseStones[1] = 1;
    for (var stone = 1; stone <= 14; stone++) {
      for (var lane = 0; lane < 2; lane++) {
        game.chooseStone(stone);
        final q = game.current!;
        game.submit(stone == 14 ? (q.answer + 1) % 3 : q.answer);
        if (game.lootPending) game.declineLoot();
        game.nextTurn();
      }
    }
    expect(game.tiebreakAnswers, 0);
    expect(game.chooseTiebreak(), isTrue);
    game.submit(game.current!.answer);
    expect(game.finished, isFalse, reason: 'the other player still answers');
  });

  test('both right means another round; three tied rounds are a draw', () {
    final game = tied();
    for (var round = 1; round <= 3; round++) {
      expect(game.tiebreakRound, round);
      for (var lane = 0; lane < 2; lane++) {
        expect(game.chooseTiebreak(), isTrue);
        game.submit(game.current!.answer);
        if (!game.finished) game.nextTurn();
      }
    }
    expect(game.finished, isTrue);
    expect(game.resultWinner, isNull);
  });

  test('online castle (no tiebreak flag) still ends in a draw', () {
    final game = RaceMatch([bank(), bank(100)], castle: true);
    for (var stone = 1; stone <= 14; stone++) {
      for (var lane = 0; lane < 2; lane++) {
        game.chooseStone(stone);
        game.submit(game.current!.answer);
        game.nextTurn();
      }
    }
    expect(game.inTiebreak, isFalse);
    expect(game.finished, isTrue);
    expect(game.resultWinner, isNull);
  });
}

void _playAnyStone(RaceMatch game) {
  final stone = [for (var s = 1; s <= RaceMatch.stationCount; s++) s]
      .firstWhere(game.canChooseStone);
  game.chooseStone(stone);
  game.timeOut();
  game.nextTurn();
}

void cannonOfferTests() {
  test('the unused cannon is offered once four stones or fewer are left', () {
    final game = RaceMatch([bank()], castle: true);
    game.unlocked[0] = true;
    for (var i = 0; i < RaceMatch.stationCount - 5; i++) {
      _playAnyStone(game);
    }
    expect(offersCannon(game), isFalse, reason: 'five stones left');
    _playAnyStone(game);
    expect(offersCannon(game), isTrue, reason: 'four stones left');
    expect(game.armCannon(), isTrue);
    expect(offersCannon(game), isFalse, reason: 'already armed');
    _playAnyStone(game);
    expect(offersCannon(game), isFalse, reason: 'the cannon is used up');
  });

  test('a player without the cannon is never asked', () {
    final game = RaceMatch([bank()], castle: true);
    for (var i = 0; i < RaceMatch.stationCount - 2; i++) {
      _playAnyStone(game);
    }
    expect(game.unlocked[0], isFalse);
    expect(offersCannon(game), isFalse);
  });
}

void surrenderTests() {
  test(
    'from 110 points a player may surrender on its turn; the other wins',
    () {
      final game = RaceMatch([bank(), bank(100)], castle: true);
      expect(game.canSurrender(0), isFalse, reason: 'no points yet');
      game.scores[0] = RaceMatch.surrenderScore - 1;
      expect(game.canSurrender(0), isFalse, reason: 'below 110');
      game.scores[0] = RaceMatch.surrenderScore;
      expect(game.canSurrender(1), isFalse, reason: 'not its turn');
      expect(game.canSurrender(0), isTrue);
      game.chooseStone(1);
      expect(game.canSurrender(0), isFalse, reason: 'not during a question');
      game.timeOut();
      game.nextTurn();
      expect(game.team, 1);
      game.chooseStone(1);
      game.timeOut();
      game.nextTurn();
      expect(game.surrender(0), isTrue);
      expect(game.finished, isTrue);
      expect(game.resultWinner, 1);
      expect(game.surrenderedBy, 0);
      expect(game.forfeited, isFalse);
    },
  );

  test('a solo castle has nobody to surrender to', () {
    final game = RaceMatch([bank()], castle: true);
    game.scores[0] = 300;
    expect(game.canSurrender(0), isFalse);
  });
}
