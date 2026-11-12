import 'package:castle_heroes/question_history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seen_questions_v1': ['أ', 'ب'],
    });
    QuestionHistory.reset();
  });

  test('Questions from another device count as older ones', () async {
    final history = await QuestionHistory.load();
    await history.merge(['ج', 'ب', 'د']);
    expect(history.seen, ['ج', 'د', 'أ', 'ب']);
    QuestionHistory.reset();
    expect((await QuestionHistory.load()).seen, ['ج', 'د', 'أ', 'ب']);
  });

  test('Recording tells the cloud copy, merging does not', () async {
    final saved = <List<String>>[];
    QuestionHistory.onSaved = saved.add;
    addTearDown(() => QuestionHistory.onSaved = null);
    final history = await QuestionHistory.load();
    await history.merge(['ج']);
    await history.record('أ');
    await history.record('أ');
    expect(saved, [
      ['ج', 'ب', 'أ'],
    ]);
  });
}
