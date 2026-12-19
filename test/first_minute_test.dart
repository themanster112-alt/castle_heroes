import 'package:castle_heroes/castle_character.dart';
import 'package:castle_heroes/first_minute.dart';
import 'package:castle_heroes/journey.dart';
import 'package:castle_heroes/main.dart';
import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('New player: one tap and the first stage map opens', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AgeChoiceScreen()));
    await tester.tap(find.byKey(const ValueKey('age-child')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final profile = await ProfileStore.load();
    expect(profile.name, defaultHeroName);
    expect(profile.age, WarriorAge.child);
    expect(find.byType(JourneyScreen), findsOneWidget);
  });

  testWidgets('Adult choice is remembered', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AgeChoiceScreen()));
    await tester.tap(find.byKey(const ValueKey('age-adult')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect((await ProfileStore.load()).age, WarriorAge.adult);
  });

  testWidgets('After the first win the name is asked once', (tester) async {
    await ProfileStore.adopt(
      defaultHeroName,
      WarriorAge.child,
      CastleCharacter.guardian,
    );
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final done = askNameOnce(context);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('first-name-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('first-name-field')), 'ليان');
    await tester.tap(find.byKey(const ValueKey('first-name-save')));
    await tester.pump(const Duration(milliseconds: 300));
    await done;
    expect((await ProfileStore.load()).name, 'ليان');
    // Never twice.
    final again = askNameOnce(context);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await again;
    expect(find.byKey(const ValueKey('first-name-dialog')), findsNothing);
  });
}
