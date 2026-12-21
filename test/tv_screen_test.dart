import 'package:castle_heroes/race_game.dart';
import 'package:castle_heroes/tv_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<RaceQuestion> bank() => List.generate(
  60,
  (i) => RaceQuestion(
    id: '$i',
    number: i,
    level: 1,
    text: 'سؤال $i',
    options: ['صح', 'خطأ', 'بديل'],
    answer: 0,
  ),
);

Map player(String name) => {'uid': name, 'name': name, 'age': 0, 'character': 0};

Future<void> show(WidgetTester tester, Map<String, dynamic>? data) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: TvBoard(
            code: '12345',
            link: 'https://example.test/?room=12345',
            data: data,
            banks: [bank(), bank()],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('TV lobby: QR code, room code and two empty slots', (t) async {
    await show(t, null);
    expect(find.byKey(const Key('tv-invite')), findsOneWidget);
    expect(find.text('12345'), findsOneWidget);
    expect(find.byKey(const Key('tv-slot-0-empty')), findsOneWidget);
    expect(find.byKey(const Key('tv-slot-1-empty')), findsOneWidget);
  });

  testWidgets('TV lobby: first player fills a slot', (t) async {
    await show(t, {
      'status': 'waiting',
      'players': [player('ليان')],
    });
    expect(find.text('ليان'), findsOneWidget);
    expect(find.byKey(const Key('tv-slot-1-empty')), findsOneWidget);
    expect(find.byKey(const Key('tv-invite')), findsOneWidget);
  });

  testWidgets('TV match: both players, scores, no QR', (t) async {
    await show(t, {
      'status': 'playing',
      'phase': 'choose',
      'seed': 7,
      'events': <String, dynamic>{},
      'players': [player('ليان'), player('سامر')],
    });
    expect(find.text('ليان'), findsWidgets);
    expect(find.text('سامر'), findsWidgets);
    expect(find.byKey(const ValueKey('castle-board')), findsOneWidget);
    expect(find.byKey(const Key('tv-pieces-left')), findsOneWidget);
    expect(find.byKey(const Key('tv-score-0')), findsOneWidget);
    expect(find.byKey(const Key('tv-invite')), findsNothing);
    expect(find.byKey(const Key('tv-choosing')), findsOneWidget);
  });

  testWidgets('TV match: shows the chosen answer and the right one', (t) async {
    await show(t, {
      'status': 'playing',
      'phase': 'result',
      'seed': 7,
      'events': {
        '0': {'kind': 'choose', 'value': 1},
        '1': {'kind': 'answer', 'value': 1},
      },
      'players': [player('ليان'), player('سامر')],
    });
    expect(find.byKey(const Key('tv-question')), findsOneWidget);
    expect(find.byKey(const Key('tv-option-right')), findsOneWidget);
    expect(find.byKey(const Key('tv-option-wrong')), findsOneWidget);
    // The right one glows green and the wrong pick red: no arrow or label.
    expect(find.textContaining('◀ اختار'), findsNothing);
  });

  testWidgets('TV match: helpers show as available for each player', (t) async {
    await show(t, {
      'status': 'playing',
      'phase': 'choose',
      'seed': 7,
      'events': <String, dynamic>{},
      'players': [player('ليان'), player('سامر')],
    });
    expect(find.byKey(const Key('tv-helper-0-حذف-on')), findsOneWidget);
    expect(find.byKey(const Key('tv-helper-1-وقت-on')), findsOneWidget);
    expect(find.byKey(const Key('tv-helper-0-قذيفة-off')), findsOneWidget);
  });

  testWidgets('TV end of match: result screen', (t) async {
    await show(t, {
      'status': 'finished',
      'phase': 'finished',
      'seed': 7,
      'events': <String, dynamic>{},
      'players': [player('ليان'), player('سامر')],
    });
    expect(find.byKey(const Key('tv-party')), findsOneWidget);
    expect(find.byKey(const Key('tv-result')), findsOneWidget);
    expect(find.byKey(const Key('tv-stats')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
