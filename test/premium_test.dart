import 'dart:math';

import 'package:castle_heroes/ads.dart';
import 'package:castle_heroes/premium.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Widget host(Future<void> Function(BuildContext) run) => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('go'),
          onPressed: () => run(context),
          child: const Text('go'),
        ),
      ),
    ),
  );

  test('The parent gate reads Arabic-Indic digits too', () {
    expect(parseDigits(' 35 '), 35);
    expect(parseDigits('٣٥'), 35);
    expect(parseDigits('۳۵'), 35);
    expect(parseDigits('٣ 5'), isNull);
    expect(parseDigits(''), isNull);
  });

  testWidgets('The parent gate opens only for the right answer', (
    tester,
  ) async {
    bool? result;
    // Random(1) fixes the two numbers; read them from the dialog.
    await tester.pumpWidget(
      host(
        (context) async => result = await askParent(context, random: Random(1)),
      ),
    );
    Future<int> product() async {
      final text = tester
          .widget<Text>(find.textContaining('+'))
          .data!
          .replaceAll('= ؟', '')
          .split('+');
      return int.parse(text[0].trim()) + int.parse(text[1].trim());
    }

    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('parent-answer')), '1');
    await tester.tap(find.byKey(const ValueKey('parent-ok')));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('parent-answer')),
      '${await product()}',
    );
    await tester.tap(find.byKey(const ValueKey('parent-ok')));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  test('Owning the paid version is remembered', () async {
    SharedPreferences.setMockInitialValues({'premium_owned_v1': true});
    Premium.owned.value = false;
    await Premium.start();
    expect(Premium.owned.value, isTrue);
    expect(GameAds.supported, isFalse);
    Premium.owned.value = false;
  });
}
