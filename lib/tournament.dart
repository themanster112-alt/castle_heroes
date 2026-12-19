import 'dart:math';

import 'package:flutter/material.dart';

import 'castle_character.dart';

/// A four-player knockout run from the television (web only): two semi-finals
/// and a final. Every match is an ordinary online room.
abstract final class Bracket {
  static const size = 4;

  /// The matches in the order they are played.
  static const order = ['sf1', 'sf2', 'final'];

  static String title(String id) => switch (id) {
    'sf1' => 'نصف النهائي الأول',
    'sf2' => 'نصف النهائي الثاني',
    _ => 'النهائي',
  };

  /// The draw: the players in a random order, two by two.
  static Map<String, Map<String, dynamic>> draw(
    List<String> uids,
    Random random,
  ) {
    assert(uids.length == size);
    final order = List.of(uids)..shuffle(random);
    return {
      'sf1': {'a': order[0], 'b': order[1]},
      'sf2': {'a': order[2], 'b': order[3]},
      'final': {'a': null, 'b': null},
    };
  }

  /// The final's two places once both semi-finals have a winner.
  static Map<String, dynamic> withFinal(Map<String, dynamic> matches) {
    final sf1 = matches['sf1'] as Map?, sf2 = matches['sf2'] as Map?;
    final a = sf1?['winner'], b = sf2?['winner'];
    if (a == null || b == null) return matches;
    return {
      ...matches,
      'final': {...(matches['final'] as Map? ?? const {}), 'a': a, 'b': b},
    };
  }

  /// The match to play now: the first one with two players and no winner.
  static String? current(Map<String, dynamic> matches) {
    for (final id in order) {
      final match = matches[id] as Map?;
      if (match == null) return null;
      if (match['a'] == null || match['b'] == null) return null;
      if (match['winner'] == null) return id;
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

/// The bracket as three boxes: names, a tick for the winner, and a dot for the
/// match playing now.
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
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [_box('sf1'), SizedBox(height: 24 * scale), _box('sf2')],
      ),
      SizedBox(width: 40 * scale),
      _box('final'),
    ],
  );

  Widget _name(String? uid, String? winner) {
    final profile = uid == null ? null : players[uid] as Map?;
    final won = winner != null && winner == uid;
    final lost = winner != null && uid != null && winner != uid;
    final character = profile == null
        ? null
        : CastleCharacter.values[profile['character'] as int].current;
    return Container(
      key: Key('bracket-${uid ?? 'empty'}-${won ? 'won' : lost ? 'lost' : 'open'}'),
      width: 260 * scale,
      padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 6 * scale),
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
                fontWeight: uid == me || won ? FontWeight.w900 : FontWeight.normal,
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
              (live ? '🔴 ' : '') + Bracket.title(id),
              style: TextStyle(
                fontSize: 20 * scale,
                color: live ? Colors.amber : Colors.white60,
              ),
            ),
          ),
          _name(match['a'] as String?, winner),
          Divider(height: 1, color: Colors.white24, indent: 10, endIndent: 10),
          _name(match['b'] as String?, winner),
        ],
      ),
    );
  }
}
