import 'package:castle_heroes/share_challenge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('The challenge text carries the stars, the stage and the store link', () {
    final text = challengeText(stars: 3, title: 'المرحلة 7', score: 90);
    expect(text, contains('⭐⭐⭐'));
    expect(text, contains('المرحلة 7'));
    expect(text, contains('90 نقطة'));
    expect(text, contains(playStoreLink));
    expect(challengeText(stars: 0, title: 'x'), contains('⭐'));
  });
}
