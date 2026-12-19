import 'package:castle_heroes/tv_tournament.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('TV menu offers a match and a tournament', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TvMenu()));
    expect(find.byKey(const Key('tv-menu-match')), findsOneWidget);
    expect(find.byKey(const Key('tv-menu-tournament')), findsOneWidget);
  });
}
