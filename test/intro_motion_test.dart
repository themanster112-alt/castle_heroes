import 'package:castle_heroes/intro_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  calmTests();
  testWidgets('the motion ends in the next screen, or sooner on a tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: IntroMotion(next: Text('next'))),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('next'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: const IntroMotion(next: Text('skipped')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('intro-motion')));
    await tester.pumpAndSettle();
    expect(find.text('skipped'), findsOneWidget);
  });

  test('it shows once a day', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await IntroMotion.dueToday(), isTrue);
    expect(await IntroMotion.dueToday(), isFalse);
  });
}

void calmTests() {
  testWidgets('with reduced motion it still plays, calmly', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(home: IntroMotion(next: Text('next'))),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('intro-motion')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);
  });
}
