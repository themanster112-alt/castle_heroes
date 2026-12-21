import 'dart:math';

import 'package:castle_heroes/tournament.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('draw pairs the four players once each', () {
    final m = Bracket.draw(['a', 'b', 'c', 'd'], Random(1));
    final all = [
      m['sf1']!['a'],
      m['sf1']!['b'],
      m['sf2']!['a'],
      m['sf2']!['b'],
    ];
    expect(all.toSet(), {'a', 'b', 'c', 'd'});
    expect(m['final']!['a'], isNull);
    expect(m.containsKey('qf1'), isFalse);
    expect(Bracket.current(m), 'sf1');
  });

  test('every size from three to six plays through to one champion', () {
    final expectedMatches = {3: 2, 4: 3, 5: 4, 6: 5};
    for (var n = Bracket.minPlayers; n <= Bracket.maxPlayers; n++) {
      for (var seed = 0; seed < 20; seed++) {
        final uids = [for (var i = 0; i < n; i++) 'p$i'];
        var m = Map<String, dynamic>.from(Bracket.draw(uids, Random(seed)));
        expect(m.length, expectedMatches[n], reason: '$n players');
        final played = <String>[];
        final appeared = <String>{};
        String? id;
        var guard = 0;
        while ((id = Bracket.current(m)) != null && guard++ < 10) {
          final match = m[id] as Map;
          appeared
            ..add(match['a'] as String)
            ..add(match['b'] as String);
          expect(played, isNot(contains(id)));
          played.add(id!);
          // The first player of every match wins.
          m[id] = {...match, 'winner': match['a']};
          m = Bracket.advance(m);
        }
        expect(played.length, expectedMatches[n], reason: '$n players');
        expect(played.last, 'final');
        expect(Bracket.champion(m), isNotNull);
        expect(appeared, uids.toSet(), reason: 'everyone plays at least once');
      }
    }
  });

  test('a bye: the player seeded first waits in the next round', () {
    final m = Bracket.draw(['a', 'b', 'c', 'd', 'e', 'f'], Random(3));
    expect(m.keys, ['qf1', 'qf2', 'sf1', 'sf2', 'final']);
    expect(m['sf1']!['b'], isNull);
    expect(m['sf1']!['fb'], 'qf1');
    expect(
      m['sf1']!['a'],
      isNotNull,
      reason: 'seed 1 is already in the semi-final',
    );
    expect(Bracket.current(m), 'qf1');
    final three = Bracket.draw(['a', 'b', 'c'], Random(3));
    expect(three['final']!['a'], isNotNull);
    expect(Bracket.current(three), 'sf1');
  });

  test('winnerLane prefers the result, then the higher score', () {
    expect(Bracket.winnerLane(1, [9, 3]), 1);
    expect(Bracket.winnerLane(null, [3, 9]), 1);
    expect(Bracket.winnerLane(null, [9, 3]), 0);
  });

  testWidgets('BracketView shows the boxes of the matches that exist', (
    tester,
  ) async {
    final players = {
      for (final u in ['a', 'b', 'c', 'd'])
        u: {'name': 'لاعب $u', 'age': 0, 'character': 0},
    };
    final matches = {
      'sf1': {'a': 'a', 'b': 'b', 'winner': 'a'},
      'sf2': {'a': 'c', 'b': 'd'},
      'final': {'a': 'a', 'b': null},
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BracketView(
            players: players,
            matches: matches,
            playingNow: 'sf2',
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('bracket-sf1')), findsOneWidget);
    expect(find.byKey(const Key('bracket-sf2')), findsOneWidget);
    expect(find.byKey(const Key('bracket-final')), findsOneWidget);
    expect(find.byKey(const Key('bracket-a-won')), findsWidgets);
    expect(find.byKey(const Key('bracket-qf1')), findsNothing);
  });

  testWidgets('BracketView with six players has quarter-finals too', (
    tester,
  ) async {
    final uids = ['a', 'b', 'c', 'd', 'e', 'f'];
    final players = {
      for (final u in uids) u: {'name': 'لاعب $u', 'age': 0, 'character': 0},
    };
    final matches = Bracket.draw(uids, Random(2));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FittedBox(
            child: BracketView(
              players: players,
              matches: matches,
              playingNow: 'qf1',
            ),
          ),
        ),
      ),
    );
    for (final id in ['qf1', 'qf2', 'sf1', 'sf2', 'final']) {
      expect(find.byKey(Key('bracket-$id')), findsOneWidget, reason: id);
    }
  });
}
