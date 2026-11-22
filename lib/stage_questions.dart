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
  // The whole first kingdom asks easy questions only (owner's choice).
  final levels = stage.kingdom == 0 && !stage.daily
      ? {1}
      : switch (stage.cycle) {
          0 => {1, 2},
          1 => {1, 2, 3},
          _ => {2, 3},
        };
  final bank = await repository.load(stage.age);
  final history = await QuestionHistory.load();
  final seen = history.seen.toSet();
  final fits = where ?? (_) => true;
  final rng = random ?? Random();
  final pool =
      bank.questions
          .where((q) => anyLevel || levels.contains(q.level ?? 2))
          .where(fits)
          .toList()
        ..shuffle(rng);
  // Too few easy ones: medium ones fill in after them.
  if (pool.length < count && !anyLevel && levels.length == 1) {
    pool.addAll(
      bank.questions.where((q) => q.level == 2 && fits(q)).toList()
        ..shuffle(rng),
    );
  }
  // Unseen questions first, keeping that order. The daily challenge is the
  // same for everyone: no unseen-first order.
  final ordered = stage.daily
      ? pool
      : [
          ...pool.where((q) => !seen.contains(q.normalizedText)),
          ...pool.where((q) => seen.contains(q.normalizedText)),
        ];
  final chosen = ordered.take(count).toList();
  for (final q in chosen) {
    unawaited(history.record(q.normalizedText));
  }
  return chosen;
}
