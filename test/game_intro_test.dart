import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Every game of the journey, but the castle, has its explanation', () {
    for (final kind in StageKind.values) {
      if (kind == StageKind.castle) continue;
      expect(GameIntro.how[kind], isNotNull, reason: kind.name);
      expect(GameIntro.how[kind]!.length, greaterThan(40), reason: kind.name);
    }
  });
}
