import 'dart:async';
import 'dart:math';

import 'journey.dart';
import 'question_history.dart';
import 'race_game.dart';

/// Questions for a journey mini-game: levels grow with the cycle, unseen
/// questions come first, and the chosen ones count as seen.
Future<List<RaceQuestion>> pickStageQuestions(
  JourneyStage stage, {
  required int count,
  bool Function(RaceQuestion question)? where,
  bool anyLevel = false,
  QuestionRepository repository = const QuestionRepository(),
  Random? random,
}) async {
  final levels = switch (stage.cycle) {
    0 => {1, 2},
    1 => {1, 2, 3},
    _ => {2, 3},
  };
  final bank = await repository.load(stage.age);
  final history = await QuestionHistory.load();
  final seen = history.seen.toSet();
  final pool =
      bank.questions
          .where((q) => anyLevel || levels.contains(q.level ?? 2))
          .where(where ?? (_) => true)
          .toList()
        ..shuffle(random ?? Random());
  // The daily challenge is the same for everyone: no unseen-first order.
  if (!stage.daily) {
    pool.sort(
      (a, b) =>
          (seen.contains(a.normalizedText) ? 1 : 0) -
          (seen.contains(b.normalizedText) ? 1 : 0),
    );
  }
  final chosen = pool.take(count).toList();
  for (final q in chosen) {
    unawaited(history.record(q.normalizedText));
  }
  return chosen;
}
