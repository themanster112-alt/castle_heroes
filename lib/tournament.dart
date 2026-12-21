import 'dart:math';

import 'package:flutter/material.dart';

import 'castle_character.dart';

/// A knockout run from the television (web only) for three to six players:
/// quarter-finals only when there are more than four players, then the
/// semi-finals and the final. Players the draw seeds first wait in the
/// next round (a bye). Every match is an ordinary online room.
abstract final class Bracket {
  static const minPlayers = 3, maxPlayers = 6;

  /// The matches in the order they can be played.
  static const order = ['qf1', 'qf2', 'sf1', 'sf2', 'final'];

  /// The round a match belongs to, for the columns of the bracket.
  static const rounds = [
    ['qf1', 'qf2'],
    ['sf1', 'sf2'],
    ['final'],
  ];

  static String title(String id, [Map<String, dynamic>? matches]) {
    final single = matches != null;
    return switch (id) {
      'qf1' =>
        single && !matches.containsKey('qf2')
            ? 'ربع النهائي'
            : 'ربع النهائي الأول',
      'qf2' => 'ربع النهائي الثاني',
      'sf1' =>
        single && !matches.containsKey('sf2')
            ? 'نصف النهائي'
            : 'نصف النهائي الأول',
      'sf2' => 'نصف النهائي الثاني',
      _ => 'النهائي',
    };
  }

  /// The draw: the players in a random order. The first ones wait in the next
  /// round; a match's `fa` / `fb` name the match whose winner fills a place.
  ///   3: sf1 (2 and 3), the first goes straight to the final.
  ///   4: sf1 (1, 2), sf2 (3, 4).
  ///   5: qf1 (4, 5); sf1 (1, qf1); sf2 (2, 3).
  ///   6: qf1 (3, 4), qf2 (5, 6); sf1 (1, qf1); sf2 (2, qf2).
  static Map<String, Map<String, dynamic>> draw(
    List<String> uids,
    Random random,
  ) {
    assert(uids.length >= minPlayers && uids.length <= maxPlayers);
    final p = List.of(uids)..shuffle(random);
    Map<String, dynamic> pair(Object? a, Object? b) => {
      if (a is String) 'a': a else 'a': null,
      if (b is String) 'b': b else 'b': null,
      if (a is Map) 'fa': a['from'],
      if (b is Map) 'fb': b['from'],
    };
    Map<String, dynamic> from(String id) => {'from': id};
    return switch (p.length) {
      3 => {'sf1': pair(p[1], p[2]), 'final': pair(p[0], from('sf1'))},
      4 => {
        'sf1': pair(p[0], p[1]),
        'sf2': pair(p[2], p[3]),
        'final': pair(from('sf1'), from('sf2')),
      },
      5 => {
        'qf1': pair(p[3], p[4]),
        'sf1': pair(p[0], from('qf1')),
        'sf2': pair(p[1], p[2]),
        'final': pair(from('sf1'), from('sf2')),
      },
      _ => {
        'qf1': pair(p[2], p[3]),
        'qf2': pair(p[4], p[5]),
        'sf1': pair(p[0], from('qf1')),
        'sf2': pair(p[1], from('qf2')),
        'final': pair(from('sf1'), from('sf2')),
      },
    };
  }

  /// Fills the places that wait for the winner of an earlier match.
  static Map<String, dynamic> advance(Map<String, dynamic> matches) {
    final result = Map<String, dynamic>.from(matches);
    for (final id in order) {
      final match = result[id] as Map?;
      if (match == null) continue;
      final next = Map<String, dynamic>.from(match);
      for (final (place, source) in [('a', 'fa'), ('b', 'fb')]) {
        final from = match[source] as String?;
        if (from == null) continue;
        final winner = (result[from] as Map?)?['winner'];
        if (winner != null) next[place] = winner;
      }
      result[id] = next;
    }
    return result;
  }

  /// The match to play now: the first one with two players and no winner.
  static String? current(Map<String, dynamic> matches) {
    for (final id in order) {
      final match = matches[id] as Map?;
      if (match == null) continue;
      if (match['winner'] != null) continue;
      if (match['a'] == null || match['b'] == null) continue;
      return id;
    }
    return null;
  }

  static String? champion(Map<String, dynamic> matches) =>
      (matches['final'] as Map?)?['winner'] as String?;

  /// The lane (0 or 1) that won a finished room; the higher score decides
  /// even when the match ended early.
  static int winnerLane(int? resultWinner, List<int> scores) {
    if (resultWinner != null) return resultWinner;
    if (scores[0] != scores[1]) return scores[0] > scores[1] ? 0 : 1;
    return 0;
  }
}

/// The bracket as columns of boxes: names, a tick for the winner, and a dot
/// for the match playing now.
class BracketView extends StatelessWidget {
  final Map<String, dynamic> players; // uid -> profile
  final Map<String, dynamic> matches;
  final String? playingNow;
  final String? me;
  final double scale;
  const BracketView({
    super.key,
    required this.players,
    required this.matches,
    this.playingNow,
    this.me,
    this.scale = 1,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final round in Bracket.rounds)
        if (round.any(matches.containsKey)) ...[
          if (round != Bracket.rounds.first) SizedBox(width: 40 * scale),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final id in round)
                if (matches.containsKey(id)) ...[
                  if (id != round.first) SizedBox(height: 24 * scale),
                  _box(id),
                ],
            ],
          ),
        ],
    ],
  );

  Widget _name(String? uid, String? winner, String place) {
    final profile = uid == null ? null : players[uid] as Map?;
    final won = winner != null && winner == uid;
    final lost = winner != null && uid != null && winner != uid;
    final character = profile == null
        ? null
        : CastleCharacter.values[profile['character'] as int].current;
    return Container(
      // An empty place needs its own key: both places of a match may be empty.
      key: Key(
        uid == null
            ? 'bracket-empty-$place'
            : 'bracket-$uid-${won
                  ? 'won'
                  : lost
                  ? 'lost'
                  : 'open'}',
      ),
      width: 260 * scale,
      padding: EdgeInsets.symmetric(
        horizontal: 10 * scale,
        vertical: 6 * scale,
      ),
      child: Row(
        children: [
          if (character != null)
            CharacterPortrait(character: character, size: 40 * scale)
          else
            SizedBox(width: 40 * scale, height: 40 * scale),
          SizedBox(width: 8 * scale),
          Expanded(
            child: Text(
              profile?['name'] as String? ?? '؟',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 26 * scale,
                fontWeight: uid == me || won
                    ? FontWeight.w900
                    : FontWeight.normal,
                color: lost ? Colors.white38 : Colors.white,
                decoration: lost ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (won) Text('✅', style: TextStyle(fontSize: 24 * scale)),
        ],
      ),
    );
  }

  Widget _box(String id) {
    final match = (matches[id] as Map?) ?? const {};
    final winner = match['winner'] as String?;
    final live = playingNow == id;
    return Container(
      key: Key('bracket-$id'),
      margin: EdgeInsets.symmetric(vertical: 4 * scale),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(
          color: live ? Colors.amber : Colors.white24,
          width: live ? 4 : 2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 6 * scale),
            child: Text(
              (live ? '🔴 ' : '') + Bracket.title(id, matches),
              style: TextStyle(
                fontSize: 20 * scale,
                color: live ? Colors.amber : Colors.white60,
              ),
            ),
          ),
          _name(match['a'] as String?, winner, 'a'),
          Divider(height: 1, color: Colors.white24, indent: 10, endIndent: 10),
          _name(match['b'] as String?, winner, 'b'),
        ],
      ),
    );
  }
}
