import 'package:castle_heroes/player_profile.dart';
import 'package:castle_heroes/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('The next title and the stars it needs', () {
    expect(nextTitle(0), (75, 'فارس القلعة'));
    expect(nextTitle(80), (225, 'قائد القلعة'));
    expect(nextTitle(700), (750, 'ملك القلعة'));
    expect(nextTitle(750), isNull);
  });

  testWidgets('A new title is celebrated once, with the next one', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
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
    Future<void> journey(int stars) => tester.runAsync(
      () => ProfileStore.recordJourney(
        stars: stars,
        castles: 0,
        memoryPerfect: 0,
        spiesCaught: 0,
        vaultsPerfect: 0,
      ),
    );
    Future<void> celebrate() async {
      // ignore: unawaited_futures
      celebrateNewTitle(context);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // The first time only remembers the title.
    await journey(10);
    await celebrate();
    expect(find.byKey(const ValueKey('title-party')), findsNothing);

    // A new title: the party, and what comes next.
    await journey(80);
    await celebrate();
    expect(find.byKey(const ValueKey('title-party')), findsOneWidget);
    expect(find.text('أصبحت فارس القلعة'), findsOneWidget);
    expect(find.textContaining('اللقب التالي: قائد القلعة'), findsOneWidget);
    expect(find.textContaining('بقي لك 145 نجمة'), findsOneWidget);
    await tester.tap(find.text('يا سلام! 🎊'));
    await tester.pump(const Duration(seconds: 1));

    // The same title again: no second party.
    await journey(90);
    await celebrate();
    expect(find.byKey(const ValueKey('title-party')), findsNothing);
  });
}
