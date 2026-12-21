import 'dart:math';
import 'dart:convert';

import 'race_game.dart';

/// Replaying the same ordered commands against the same banks synchronizes both devices.
class OnlineMatch {
  // 4 adds the "eliminate" and "extend" helpers (state: helpersUsed; the
  // removed option is replayed from events). 5 is the castle board: every
  // stone is played once (state: stones) and the higher score wins.
  static const version = 5;

  /// The quick match of a tournament (web): nine stones, no easy ones.
  static const quickVersion = 6;

  /// Seconds to choose a stone; then the turn is forfeited.
  static const chooseSeconds = 45;

  /// A forfeit gives the opponent the win only when this many stones or fewer
  /// are left; earlier the match is incomplete, with no winner.
  static const forfeitWinStonesLeft = 8;

  /// The same for a quick match (18 stones in all).
  static const quickForfeitWinStonesLeft = 6;
  final Map<String, dynamic> data;
  final RaceMatch game;
  OnlineMatch._(this.data, this.game);

  factory OnlineMatch(
    Map<String, dynamic> data,
    List<List<RaceQuestion>> banks, {
    // Questions this device saw before: a new choice prefers others. Replayed
    // choices carry their question, so the other device need not know this.
    List<String> seenBefore = const [],
  }) {
    final players = (data['players'] as List).cast<Map>();
    final game = RaceMatch(
      players
          .map((p) => List<RaceQuestion>.of(banks[p['age'] as int]))
          .toList(),
      random: Random(data['seed'] as int),
      optionSalt: data['seed'] as int,
      castle: true,
      tiebreak: true,
      lootInTiebreak: true,
      lootAfterEliminate: true,
      quick: data['protocol'] == quickVersion,
      seenBefore: seenBefore,
    );
    final seed = data['seed'] as int;
    for (var lane = 0; lane < game.banks.length; lane++) {
      game.surpriseStones[lane] = (lane == 0 ? seed : seed ~/ 14) % 14 + 1;
    }
    final events = Map<String, dynamic>.from(data['events'] as Map);
    for (var i = 0; i < events.length; i++) {
      final event = Map<String, dynamic>.from(events['$i'] as Map);
      if (['choose', 'tiebreak'].contains(event['kind']) &&
          event['question'] != null) {
        final age = players[game.team]['age'];
        final level = event['kind'] == 'tiebreak'
            ? game.tiebreakLevel
            : RaceMatch.stoneLevel(event['value'] as int);
        final candidates = level == null
            ? const <RaceQuestion>[]
            : game.available(level);
        final question = candidates
            .where((q) => '${age}_${q.id}' == event['question'])
            .firstOrNull;
        if (question == null) throw StateError('السؤال غير متاح');
        event['selectedQuestion'] = question;
      }
      apply(game, event);
    }
    final match = OnlineMatch._(data, game);
    if (data['state'] != null) {
      final state = Map<String, dynamic>.from(data['state'] as Map);
      final expected = match.snapshot();
      if (state.length != expected.length ||
          !expected.entries.every(
            (entry) =>
                jsonEncode(_ordered(state[entry.key])) ==
                jsonEncode(_ordered(entry.value)),
          )) {
        throw StateError('حالة المباراة غير متطابقة مع أوامرها');
      }
    }
    return match;
  }

  /// Maps with sorted string keys, so two equal values encode identically
  /// whatever key order (or key type) the platform returned.
  static Object? _ordered(Object? value) => switch (value) {
    Map() => {
      for (final key in value.keys.map((k) => '$k').toList()..sort())
        key: _ordered(value.entries.firstWhere((e) => '${e.key}' == key).value),
    },
    List() => [for (final item in value) _ordered(item)],
    _ => value,
  };

  Map<String, dynamic> snapshot() {
    final players = (data['players'] as List).cast<Map>();
    List<int> remaining(int level) => List.generate(
      game.banks.length,
      (lane) => game.banks[lane]
          .where(
            (q) =>
                game.levelOf(lane, q) == level &&
                !game.usedTexts.contains(q.normalizedText),
          )
          .length,
    );
    return {
      'team': game.team,
      'scores': game.scores,
      'easy': game.answeredCounts.map((counts) => counts[0]).toList(),
      'medium': game.answeredCounts.map((counts) => counts[1]).toList(),
      'hard': game.answeredCounts.map((counts) => counts[2]).toList(),
      'cannonUsed': game.cannonUsed,
      'lootUsed': game.lootUsed,
      'cannonArmed': game.cannonArmed,
      'question': game.current == null
          ? null
          : '${players[game.team]['age']}_${game.current!.id}',
      'level': game.chosenLevel ?? 0,
      'wrongOption': game.wrongOption,
      'usedTexts': game.usedTexts.toList(),
      'remEasy': remaining(1),
      'remMedium': remaining(2),
      'remHard': remaining(3),
      'surprises': game.surpriseStones,
      'surpriseClaimed': game.surpriseClaimed,
      'surpriseQuestion': game.surpriseQuestion,
      'winner': game.winner,
      // One key for both helpers: [eliminate×2 lanes, extend×2 lanes].
      'helpersUsed': [...game.eliminateUsed, ...game.extendUsed],
      // A map by lane, not a list of lists: Firestore's client SDKs refuse
      // arrays directly inside arrays ("Nested arrays are not supported").
      'stones': {
        for (var lane = 0; lane < game.usedStones.length; lane++)
          '$lane': game.usedStones[lane],
      },
      'answered': game.answered,
    };
  }

  static void apply(RaceMatch game, Map<String, dynamic> event) {
    final kind = event['kind'];
    final value = event['value'] as int?;
    switch (kind) {
      case 'choose':
        if (!game.chooseStone(
          value!,
          selectedQuestion: event['selectedQuestion'] as RaceQuestion?,
        )) {
          throw StateError('اختيار سؤال غير متاح');
        }
      case 'tiebreak':
        if (!game.chooseTiebreak(
          selectedQuestion: event['selectedQuestion'] as RaceQuestion?,
        )) {
          throw StateError('سؤال الحسم غير متاح');
        }
      case 'extend':
        if (!game.extendTime()) throw StateError('الوقت الإضافي غير متاح');
      case 'eliminate':
        if (value == null || !game.eliminate(value)) {
          throw StateError('حذف الإجابة غير متاح');
        }
      case 'cannon':
        if (!game.armCannon()) throw StateError('القذيفة غير متاحة');
      case 'answer':
        if (game.current == null ||
            game.answered ||
            value == null ||
            value < 0 ||
            value >= game.current!.options.length ||
            (game.lootPending && value == game.wrongOption)) {
          throw StateError('إجابة غير متاحة');
        }
        if (game.lootPending) {
          game.stealLoot(value);
        } else {
          game.submit(value);
        }
      case 'timeout':
        if (game.current == null || game.answered) {
          throw StateError('لا يوجد سؤال');
        }
        if (game.lootPending) {
          game.declineLoot();
        } else {
          game.timeOut();
        }
      case 'decline':
        if (!game.lootPending) throw StateError('لا توجد غنيمة');
        game.declineLoot();
      case 'next':
        if (!game.answered || game.lootPending) {
          throw StateError('السؤال لم ينته');
        }
        if (game.finished) {
          game.current = null;
          game.eliminated = null;
          game.chosenLevel = null;
          game.wrongOption = null;
          game.answered = false;
          game.cannonArmed = false;
          game.surpriseQuestion = false;
        } else {
          game.nextTurn();
        }
      case 'skip':
        if (game.current != null || game.hasPlayableQuestion) {
          throw StateError('الدور متاح');
        }
        game.skipExhaustedTurn();
      case 'forfeit':
        if (game.current != null || game.finished) {
          throw StateError('لا يمكن إنهاء هذا الدور');
        }
        final left =
            game.banks.length * game.stoneTotal -
            game.usedStones.fold<int>(0, (sum, s) => sum + s.length);
        game.forfeited = true;
        if (left <=
            (game.quick ? quickForfeitWinStonesLeft : forfeitWinStonesLeft)) {
          game.winner = game.opponent;
          game.feedback = 'انتهت مهلة اختيار القطعة؛ فاز اللاعب الآخر لعدم الاستجابة. لا أوسمة في هذه المباراة.';
        } else {
          game.winner = RaceMatch.noWinner;
          game.feedback = 'انتهت مهلة اختيار القطعة قبل اكتمال المباراة؛ المباراة غير مكتملة، بلا فائز ولا أوسمة.';
        }
      case 'surrender':
        if (!game.surrender(game.team)) {
          throw StateError('لا يمكن الاستسلام الآن');
        }
      default:
        throw StateError('أمر غير معروف');
    }
  }

  static String phase(RaceMatch game) => game.current != null
      ? game.answered
            ? 'result'
            : game.lootPending
            ? 'loot'
            : 'answer'
      : game.finished
      ? 'finished'
      : 'choose';
}
