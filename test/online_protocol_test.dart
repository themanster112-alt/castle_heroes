import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/online_service.dart';
import 'package:castle_heroes/online_match.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/server_clock.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> copy(Map<String, dynamic> value) =>
    jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

void main() {
  test(
    'Server clock advances monotonically without reading the device wall clock',
    () {
      var elapsed = Duration.zero;
      final clock = ServerClock(readElapsed: () => elapsed);
      expect(() => clock.now, throwsStateError);
      final server = DateTime.utc(2026, 10, 21, 12);
      clock.synchronize(server, roundTrip: const Duration(seconds: 2));
      elapsed = const Duration(seconds: 14);
      expect(clock.now, server.add(const Duration(seconds: 15)));
      clock.synchronize(server.add(const Duration(minutes: 1)));
      elapsed = const Duration(seconds: 19);
      expect(clock.now, server.add(const Duration(minutes: 1, seconds: 5)));
    },
  );

  test('Validated snapshots and command fixtures cover all online transitions', () {
    final banks = <List<RaceQuestion>>[];
    for (final name in ['children_questions', 'adults_questions']) {
      final content = File('data/$name.json').readAsStringSync();
      banks.add(
        (jsonDecode(content) as List)
            .map(
              (item) => RaceQuestion.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number)),
      );
    }
    // As the app computes it for the banks it plays online with.
    final version = OnlineService.versionOf(banks);
    Map<String, dynamic> fresh() => {
      'protocol': OnlineMatch.version,
      'version': version,
      'seed': 7,
      'events': <String, dynamic>{},
      'revision': 0,
      'players': [
        {'uid': 'host', 'name': 'فحص المضيف', 'age': 0, 'character': 0},
        {'uid': 'guest', 'name': 'فحص الضيف', 'age': 1, 'character': 1},
      ],
      'phase': 'choose',
      'status': 'playing',
      'turnUid': 'host',
      'phaseSeconds': OnlineMatch.chooseSeconds,
    };
    final fixtures = <Map<String, dynamic>>[];
    var data = fresh();
    data['state'] = OnlineMatch(data, banks).snapshot();
    final initial = copy(data);
    Map<String, dynamic> step(String kind, [int? value, String? label]) {
      final before = copy(data);
      final match = OnlineMatch(before, banks);
      final wasLoot = match.game.lootPending;
      final actor = ['next', 'timeout', 'forfeit'].contains(kind)
          ? 1 - match.game.team
          : match.game.answeringTeam;
      final event = <String, dynamic>{
        'kind': kind,
        'value': value,
        'actor': actor,
      };
      OnlineMatch.apply(match.game, event);
      if (kind == 'choose' || kind == 'tiebreak') {
        event['question'] =
            '${(before['players'] as List)[match.game.team]['age']}_${match.game.current!.id}';
      }
      final phase = OnlineMatch.phase(match.game);
      final revision = before['revision'] as int;
      data = copy({
        ...before,
        'events': {...before['events'] as Map, '$revision': event},
        'revision': revision + 1,
        'state': match.snapshot(),
        'phase': phase,
        'status': phase == 'finished' ? 'finished' : 'playing',
        'turnUid': (before['players'] as List)[match.game.answeringTeam]['uid'],
        'phaseSeconds': phase == 'choose'
            ? OnlineMatch.chooseSeconds
            : ['answer', 'loot'].contains(phase)
            ? RaceMatch.questionSeconds
            : phase == 'result'
            ? (wasLoot && kind == 'answer' ? 6 : 3)
            : 0,
      });
      // Replay must reproduce every independently serialized state, not just the final score.
      expect(OnlineMatch(data, banks).snapshot(), data['state']);
      if (label != null) {
        fixtures.add({'label': label, 'before': before, 'after': copy(data)});
      }
      return data;
    }

    void reset() {
      data = copy(initial);
    }

    int answer() => OnlineMatch(data, banks).game.current!.answer;
    // Each player plays its stones in order; both answer correctly.
    void playStones(int from, int to) {
      for (var stone = from; stone <= to; stone++) {
        for (var lane = 0; lane < 2; lane++) {
          step('choose', stone);
          step('answer', answer());
          step('next');
        }
      }
    }

    step('choose', 1, 'choose easy question');
    step('answer', answer(), 'correct normal answer');
    step('next', null, 'advance result');
    step('choose', 1);
    step('answer', (answer() + 1) % 3, 'wrong answer without loot');
    step('next');
    step('choose', 2);
    step('timeout', null, 'question timeout');
    reset();
    playStones(1, 4); // 50 points each: loot opens
    final lootReady = copy(data);
    for (final mode in ['correct', 'wrong', 'decline', 'timeout']) {
      data = copy(lootReady);
      step('choose', 5);
      final right = answer();
      step('answer', (right + 1) % 3, mode == 'correct' ? 'grant loot' : null);
      expect(data['phase'], 'loot');
      if (mode == 'correct') step('answer', right, 'correct loot');
      if (mode == 'wrong') step('answer', (right + 2) % 3, 'wrong loot');
      if (mode == 'decline') step('decline', null, 'decline loot');
      if (mode == 'timeout') step('timeout', null, 'loot timeout');
    }
    reset();
    playStones(1, 9); // 150 points each: cannon opens
    final cannonReady = copy(data);
    for (final correct in [true, false]) {
      data = copy(cannonReady);
      step('cannon', null, correct ? 'activate cannon' : null);
      step('choose', 10);
      step(
        'answer',
        correct ? answer() : (answer() + 1) % 3,
        correct ? 'cannon double reward' : 'cannon penalty',
      );
    }
    // From 110 points (here 150) a player may surrender on its own turn.
    data = copy(cannonReady);
    step('surrender', null, 'surrender after 110 points');
    final surrendered = OnlineMatch(data, banks).game;
    expect(data['phase'], 'finished');
    expect(surrendered.surrenderedBy, 0);
    expect(surrendered.resultWinner, 1);
    expect(surrendered.forfeited, isFalse);
    reset();
    playStones(1, 4); // 50 points: too early
    expect(() => step('surrender'), throwsStateError);
    reset();
    step('choose', 1);
    final chosen = OnlineMatch(data, banks).game;
    final removed = chosen.eliminationChoice!;
    expect(removed, isNot(chosen.current!.answer));
    step('eliminate', removed, 'eliminate wrong option');
    expect(OnlineMatch(data, banks).game.canEliminate, isFalse);
    step('answer', answer(), 'answer after elimination');
    step('next', null, 'next clears elimination');
    expect(OnlineMatch(data, banks).game.eliminated, isNull);
    step('choose', 1);
    step('extend', null, 'extra time');
    expect(data['phaseSeconds'], RaceMatch.questionSeconds);
    expect(OnlineMatch(data, banks).game.canExtend, isFalse);
    step('answer', answer(), 'answer after extra time');
    expect((data['state'] as Map)['helpersUsed'], [true, false, false, true]);
    step('next');
    // A castle piece is played once.
    expect(() => step('choose', 1), throwsStateError);
    reset();
    // Early in the match a missed deadline leaves it incomplete: no winner.
    step('forfeit', null, 'selection deadline forfeit');
    final early = OnlineMatch(data, banks).game;
    expect(early.finished, isTrue);
    expect(early.incomplete, isTrue);
    expect(early.resultWinner, isNull);
    expect(early.forfeited, isTrue);
    reset();
    // With 8 stones or fewer left (20 of 28 played) the opponent wins.
    playStones(1, 10);
    step('forfeit', null, 'late selection forfeit');
    final late = OnlineMatch(data, banks).game;
    expect(late.incomplete, isFalse);
    expect(late.resultWinner, 1);
    expect(late.forfeited, isTrue);
    reset();
    playStones(1, 9);
    step('choose', 10);
    step('answer', answer());
    step('next');
    // 19 played, 9 left: still incomplete.
    step('forfeit');
    expect(OnlineMatch(data, banks).game.incomplete, isTrue);
    reset();
    playStones(1, 13);
    step('choose', 14);
    step('answer', answer());
    step('next');
    step('choose', 14);
    step('answer', (answer() + 1) % 3, 'last answer');
    step('decline'); // the opponent keeps its loot helper
    step('next', null, 'finish match');
    expect(data['phase'], 'finished');
    expect(OnlineMatch(data, banks).game.resultWinner, 0);
    // A tie after all 28 stones goes to "سؤال الحسم" rounds online too.
    reset();
    playStones(1, 14);
    expect(data['phase'], 'choose', reason: 'tied: not finished');
    final tied = OnlineMatch(data, banks).game;
    expect(tied.inTiebreak, isTrue);
    expect(() => step('skip'), throwsStateError);
    step('tiebreak', null, 'tiebreak question');
    expect(OnlineMatch(data, banks).game.chosenLevel, 3);
    step('answer', answer(), 'tiebreak right answer');
    step('next', null, 'tiebreak half round');
    expect(data['phase'], 'choose', reason: 'the other player answers too');
    step('tiebreak');
    final right = answer();
    step('answer', (right + 1) % 3, 'tiebreak wrong answer offers the loot');
    expect(data['phase'], 'loot');
    step('decline');
    step('next', null, 'tiebreak decides the match');
    expect(data['phase'], 'finished');
    expect(OnlineMatch(data, banks).game.resultWinner, 0);
    // A wrong first tiebreak answer: the other player steals the loot.
    reset();
    playStones(1, 14);
    step('tiebreak');
    final first = answer();
    step('answer', (first + 1) % 3, 'tiebreak first wrong answer');
    if (data['phase'] == 'loot') {
      step('answer', first, 'tiebreak loot stolen');
    }
    step('next', null, 'tiebreak after loot');
    expect(data['phase'], 'choose');
    step('tiebreak', null, 'tiebreak second player after loot');
    // A tiebreak question that runs out of time.
    reset();
    playStones(1, 14);
    step('tiebreak');
    step('timeout', null, 'tiebreak timeout');
    step('next', null, 'tiebreak after timeout');
    step('tiebreak', null, 'tiebreak second after timeout');
    // Three tied rounds end in a draw.
    reset();
    playStones(1, 14);
    for (var round = 0; round < RaceMatch.tiebreakRounds * 2; round++) {
      expect(data['phase'], 'choose');
      step('tiebreak');
      step('answer', answer());
      step('next', null, round == 5 ? 'three tied rounds draw' : null);
    }
    expect(data['phase'], 'finished');
    expect(OnlineMatch(data, banks).game.resultWinner, isNull);
    // Firestore's client SDKs refuse a list directly inside a list (the
    // Android app failed to join with "unknown"), so the room never has one.
    bool nested(Object? value, {bool inList = false}) => switch (value) {
      List() => inList || value.any((item) => nested(item, inList: true)),
      Map() => value.values.any(nested),
      _ => false,
    };
    expect(nested(initial), isFalse);
    expect(nested(data), isFalse);
    expect((data['state'] as Map)['stones'], {
      '0': [for (var stone = 1; stone <= 14; stone++) stone],
      '1': [for (var stone = 1; stone <= 14; stone++) stone],
    });
    final tampered = copy(initial);
    (tampered['state'] as Map)['scores'] = [200, 0];
    expect(() => OnlineMatch(tampered, banks), throwsStateError);
    if (const bool.fromEnvironment('EXPORT_RULE_FIXTURES')) {
      Directory('.dart_tool').createSync();
      File('.dart_tool/online-rule-fixtures.json').writeAsStringSync(
        jsonEncode({'version': version, 'initial': initial, 'cases': fixtures}),
      );
    }
    expect(fixtures.length, greaterThanOrEqualTo(16));
  });
}
