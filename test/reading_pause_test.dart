import 'package:castle_heroes/game_intro.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    AnswerPause.pause = Duration.zero;
    GameIntro.enabled = false;
  });

  testWidgets('The answers wait a moment after the question appears', (
    tester,
  ) async {
    AnswerPause.pause = const Duration(milliseconds: 1200);
    var taps = 0;
    Widget app(int question) => MaterialApp(
      home: Scaffold(
        body: AnswerPauseBuilder(
          resetKey: question,
          builder: (context, shown) => AnswersGate(
            shown: shown,
            children: [
              TextButton(
                key: const ValueKey('answer'),
                onPressed: () => taps++,
                child: const Text('جواب'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(1));
    // At first the answer cannot be touched.
    await tester.tap(find.byKey(const ValueKey('answer')), warnIfMissed: false);
    expect(taps, 0);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('answer')));
    expect(taps, 1);
    // A new question makes them wait again.
    await tester.pumpWidget(app(2));
    await tester.tap(find.byKey(const ValueKey('answer')), warnIfMissed: false);
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.tap(find.byKey(const ValueKey('answer')));
    expect(taps, 2);
  });

  testWidgets('A new game explains itself once, and again from the button', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    GameIntro.enabled = true;
    late BuildContext inside;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            inside = context;
            return const Scaffold();
          },
        ),
      ),
    );
    final first = GameIntro.show(inside, StageKind.plurals);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-intro-text')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-intro-go')));
    await tester.pumpAndSettle();
    await first;
    // Already seen: nothing shows.
    await GameIntro.show(inside, StageKind.plurals);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-intro-text')), findsNothing);
    // The help button forces it.
    final again = GameIntro.show(inside, StageKind.plurals, force: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-intro-text')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-intro-go')));
    await tester.pumpAndSettle();
    await again;
    // The other new game has its own, unseen.
    final other = GameIntro.show(inside, StageKind.antonyms);
    await tester.pumpAndSettle();
    expect(find.textContaining('فخاخ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-intro-go')));
    await tester.pumpAndSettle();
    await other;
  });
}
