import 'package:castle_heroes/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('visits count once a day; consecutive days make a run', () {
    final stats = PlayerStats();
    stats.addOpen(DateTime(2026, 11, 14, 9));
    stats.addOpen(DateTime(2026, 11, 14, 22));
    expect(stats.openDays, 1, reason: 'the same day counts once');
    stats.addOpen(DateTime(2026, 11, 15, 8));
    stats.addOpen(DateTime(2026, 11, 17, 8));
    expect(stats.openDays, 3);
    expect(stats.dayStreak, 1, reason: 'a missed day restarts the run');
    expect(stats.bestDayStreak, 2);
    // Month ends do not break a run.
    for (var day = 25; day <= 31; day++) {
      stats.addOpen(DateTime(2026, 12, day));
    }
    stats.addOpen(DateTime(2027, 1, 1));
    expect(stats.dayStreak, 8);
    expect(stats.bestDayStreak, 8);
  });

  test(
    'three days earn the visitor badge, a week the loyal one, both seen as new',
    () async {
      SharedPreferences.setMockInitialValues({});
      expect(await ProfileStore.unseenBadges(), 0);
      final earned = <String>[];
      for (var day = 1; day <= 7; day++) {
        final awards = await ProfileStore.recordOpen(DateTime(2026, 11, day));
        earned.addAll([for (final a in awards) a.badge.id]);
      }
      expect(earned, ['visitor', 'loyal']);
      expect(await ProfileStore.unseenBadges(), 2);
      await ProfileStore.clearUnseenBadges();
      expect(await ProfileStore.unseenBadges(), 0);
    },
  );

  test('merging keeps the later run and the larger counts', () {
    final phone = PlayerStats()
      ..addOpen(DateTime(2026, 11, 1))
      ..addOpen(DateTime(2026, 11, 2));
    final cloud = PlayerStats()
      ..addOpen(DateTime(2026, 10, 1))
      ..addOpen(DateTime(2026, 10, 2))
      ..addOpen(DateTime(2026, 10, 3));
    phone.merge(cloud);
    expect(phone.openDays, 3);
    expect(phone.bestDayStreak, 3);
    expect(phone.lastOpenDay, '2026-11-02');
    expect(phone.dayStreak, 2);
  });
}
