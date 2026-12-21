import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:castle_heroes/online_match.dart';
import 'package:castle_heroes/online_service.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> copy(Map<String, dynamic> value) =>
    jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

/// The quick match of a tournament (protocol 6): nine stones each, 5 medium
/// and 4 hard, no easy ones.
void main() {
  test('A quick match is nine stones each, medium first, and replays', () {
    final banks = <List<RaceQuestion>>[];
    for (final name in ['children_questions', 'adults_questions']) {
      banks.add(
        (jsonDecode(File('data/$name.json').readAsStringSync()) as List)
            .map((i) => RaceQuestion.fromJson(Map<String, dynamic>.from(i)))
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number)),
      );
    }
    final version = OnlineService.versionOf(banks).replaceFirst('5-', '6-');
    var data = <String, dynamic>{
      'protocol': OnlineMatch.quickVersion,
      'version': version,
      'seed': OnlineService.quickSeed(Random(1)),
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
    data['state'] = OnlineMatch(data, banks).snapshot();
    final initial = copy(data);
    final fixtures = <Map<String, dynamic>>[];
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
      expect(OnlineMatch(data, banks).snapshot(), data['state']);
      if (label != null) {
        fixtures.add({'label': label, 'before': before, 'after': copy(data)});
      }
      return data;
    }

    int answer() => OnlineMatch(data, banks).game.current!.answer;
    void playStones(int from, int to) {
      for (var stone = from; stone <= to; stone++) {
        for (var lane = 0; lane < 2; lane++) {
          step('choose', stone);
          step('answer', answer());
          step('next');
        }
      }
    }

    // No surprise stone: both fall on stones the quick match never plays.
    for (var i = 0; i < 200; i++) {
      final seed = OnlineService.quickSeed(Random(i));
      expect(seed, lessThan(2147483648));
      for (final stone in [seed % 14 + 1, seed ~/ 14 % 14 + 1]) {
        expect(RaceMatch.quickStones.contains(stone), isFalse, reason: '$seed');
      }
    }
    final game = OnlineMatch(data, banks).game;
    expect(game.stoneTotal, 9);
    expect(game.levelOpenFor(0, 2), isTrue, reason: 'medium is open at once');
    expect(game.levelOpenFor(0, 3), isFalse);
    expect(
      [
        for (var s = 1; s <= 14; s++)
          if (game.canChooseStone(s)) s,
      ],
      [5, 6, 7, 8, 9],
    );
    expect(() => step('choose', 3), throwsStateError, reason: 'no easy stone');
    expect(() => step('choose', 10), throwsStateError, reason: 'hard is shut');

    step('choose', 5, 'quick: medium stone at once');
    step('answer', answer(), 'quick: correct answer');
    step('next', null, 'quick: advance result');
    step('choose', 5);
    step('answer', answer());
    step('next');
    // Hard stones open after three medium ones.
    playStones(6, 7);
    var now = OnlineMatch(data, banks).game;
    expect(
      [
        for (var s = 1; s <= 14; s++)
          if (now.canChooseStone(s)) s,
      ],
      [8, 9, 10, 11, 12, 13],
    );
    playStones(8, 13);
    now = OnlineMatch(data, banks).game;
    expect(now.inTiebreak, isTrue, reason: 'tied after 18 stones');
    step('tiebreak', null, 'quick: tiebreak question');
    step('answer', answer(), 'quick: tiebreak right answer');
    step('next', null, 'quick: tiebreak half round');
    step('tiebreak');
    final right = answer();
    step('answer', (right + 1) % 3);
    if (data['phase'] == 'loot') step('decline');
    step('next', null, 'quick: tiebreak decides');
    expect(data['phase'], 'finished');

    // Forfeit: after 12 stones the opponent wins; earlier nobody does.
    data = copy(initial);
    playStones(5, 10);
    step('forfeit', null, 'quick: forfeit after 12 stones');
    expect(OnlineMatch(data, banks).game.winner, isNot(RaceMatch.noWinner));
    data = copy(initial);
    playStones(5, 9);
    step('forfeit', null, 'quick: forfeit after 10 stones');
    expect(OnlineMatch(data, banks).game.winner, RaceMatch.noWinner);

    if (const bool.fromEnvironment('EXPORT_RULE_FIXTURES')) {
      Directory('.dart_tool').createSync();
      File('.dart_tool/online-rule-fixtures-quick.json').writeAsStringSync(
        jsonEncode({'version': version, 'initial': initial, 'cases': fixtures}),
      );
    }
    expect(fixtures.length, greaterThanOrEqualTo(8));
  });
}
