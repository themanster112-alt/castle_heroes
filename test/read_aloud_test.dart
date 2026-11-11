import 'package:castle_heroes/read_aloud.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the question, then the choices joined by "or"', () {
    expect(
      ReadAloud.questionText('ما عاصمة الأردن؟', ['عمّان', 'إربد', 'العقبة']),
      'ما عاصمة الأردن؟. عمّان، أو إربد، أو العقبة',
    );
  });
}
