import 'dart:math';

import 'package:castle_heroes/tournament.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('draw pairs the four players once each', () {
    final m = Bracket.draw(['a', 'b', 'c', 'd'], Random(1));
    final all = [m['sf1']!['a'], m['sf1']!['b'], m['sf2']!['a'], m['sf2']!['b']];
    expect(all.toSet(), {'a', 'b', 'c', 'd'});
    expect(m['final']!['a'], isNull);
    expect(Bracket.current(m), 'sf1');
  });

  test('winners move to the final and the champion is the final winner', () {
    var m = <String, dynamic>{
      'sf1': {'a': 'a', 'b': 'b', 'winner': 'b'},
      'sf2': {'a': 'c', 'b': 'd'},
      'final': {'a': null, 'b': null},
    };
    expect(Bracket.current(m), 'sf2');
    m = Map.of(m)..['sf2'] = {'a': 'c', 'b': 'd', 'winner': 'c'};
    m = Bracket.withFinal(m);
    expect(Bracket.current(m), 'final');
    expect((m['final'] as Map)['a'], 'b');
    expect((m['final'] as Map)['b'], 'c');
    m['final'] = {...(m['final'] as Map), 'winner': 'c'};
    expect(Bracket.current(m), isNull);
    expect(Bracket.champion(m), 'c');
  });

  test('winnerLane prefers the result, then the higher score', () {
    expect(Bracket.winnerLane(1, [9, 3]), 1);
    expect(Bracket.winnerLane(null, [3, 9]), 1);
    expect(Bracket.winnerLane(null, [9, 3]), 0);
  });

  testWidgets('BracketView shows the three boxes', (tester) async {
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
          body: BracketView(players: players, matches: matches, playingNow: 'sf2'),
        ),
      ),
    );
    expect(find.byKey(const Key('bracket-sf1')), findsOneWidget);
    expect(find.byKey(const Key('bracket-sf2')), findsOneWidget);
    expect(find.byKey(const Key('bracket-final')), findsOneWidget);
    expect(find.byKey(const Key('bracket-a-won')), findsWidgets);
  });
}
