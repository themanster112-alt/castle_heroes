import 'dart:async';

import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/motion.dart';

/// The tests tap the answers at once and have no dialog to close; the pause
/// and the explanations have their own test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AnswerPause.pause = Duration.zero;
  GameIntro.enabled = false;
  await testMain();
}
