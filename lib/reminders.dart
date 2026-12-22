import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'daily_challenge.dart';
import 'journey.dart';
import 'race_game.dart' show WarriorAge;

/// Play reminders on the phone, at most one a day. Each visit replaces them
/// with fresh ones: the daily challenge in the late afternoon of today (if
/// not played yet) and the next two days, then "we miss you" three days and
/// a week later. Nothing is sent over the internet.
class Reminders {
  static const _key = 'reminders_on_v1';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// After how many days, and what is said.
  ///
  /// The tail goes on for two weeks (3, 7 and 14 days), so a player who
  /// stays away for a week or more still hears from
  /// the castle. Every visit replaces all of them.
  static const messages = [
    (3, 'اشتقنا لك يا بطل! ⚔️', 'أسئلة جديدة تنتظرك في القلعة.'),
    (7, 'أوسمة تنتظرك 🏅', 'العب اليوم وابدأ طريقك إلى وسام جديد.'),
    (
      14,
      'القلعة تنتظرك 🏰',
      'مرّ أسبوعان! تعال جرّب تحدّي اليوم وأسئلة جديدة.',
    ),
  ];

  /// The daily challenge reminder: the hour (local time) and the days ahead.
  static const dailyHour = 17, dailyDays = 3;

  /// What the daily reminder says: how far the next helper star is.
  static String dailyBody(int starsToHelper) => switch (starsToHelper) {
    1 => 'بقيت لك نجمة واحدة فقط لتربح نجمة مساعدة 🌟',
    2 => 'بقيت لك نجمتان فقط لتربح نجمة مساعدة 🌟',
    3 => 'بقيت لك 3 نجوم فقط لتربح نجمة مساعدة 🌟',
    _ => 'العبه واجمع نجومًا لنجمة المساعدة 🌟',
  };

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> enabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> _init() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
    );
    _ready = true;
  }

  /// On each visit: asks once for permission (Android 13+), then schedules.
  static Future<void> visit() => _schedule(ask: true);

  /// After the daily challenge: today's reminder is no longer needed.
  static Future<void> dailyPlayed() => _schedule(ask: false);

  static Future<void> _schedule({required bool ask}) async {
    if (!supported) return;
    try {
      await _init();
      if (!await enabled()) {
        await _plugin.cancelAll();
        return;
      }
      if (ask) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      await _plugin.cancelAll();
      final now = tz.TZDateTime.now(tz.UTC);
      // The daily challenge, late afternoon (local time).
      final local = DateTime.now();
      final today = DailyChallenge.dayNumber(local);
      var playedToday = false;
      var toHelper = JourneyProgress.helperEvery;
      for (final age in WarriorAge.values) {
        final days = await DailyChallenge.load(age);
        if (days.containsKey(today)) playedToday = true;
        final total = days.values.fold<int>(0, (a, b) => a + b);
        final left =
            JourneyProgress.helperEvery - total % JourneyProgress.helperEvery;
        if (total > 0 && left < toHelper) toHelper = left;
      }
      for (var day = 0; day < dailyDays; day++) {
        final at = DateTime(
          local.year,
          local.month,
          local.day + day,
          dailyHour,
        );
        if (day == 0 && (playedToday || !at.isAfter(local))) continue;
        await _plugin.zonedSchedule(
          id: 10 + day,
          scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
          title: '⚡ تحدّي اليوم ينتظرك!',
          body: dailyBody(toHelper),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'daily_challenge',
              'تحدّي اليوم',
              channelDescription: 'تذكير مرة في اليوم بتحدّي اليوم.',
              icon: 'ic_notification',
              color: Color(0xFFE9BD66),
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      for (final (index, (days, title, body)) in messages.indexed) {
        await _plugin.zonedSchedule(
          id: index + 1,
          scheduledDate: now.add(Duration(days: days)),
          title: title,
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'play_reminders',
              'تذكير باللعب',
              channelDescription: 'تذكير لطيف إذا غبت عن القلعة.',
              icon: 'ic_notification',
              color: Color(0xFFE9BD66),
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      final pending = (await _plugin.pendingNotificationRequests()).length;
      await _saveStatus('تم ✅ — $pending تذكيرات مجدولة');
    } catch (error) {
      // Reminders are a bonus; the game never stops for them. The reason is
      // kept so the owner can read it (long press on the bell).
      await _saveStatus('فشل ❌: $error');
    }
  }

  static const _statusKey = 'reminders_status_v1';

  static Future<void> _saveStatus(String text) async {
    try {
      final now = DateTime.now();
      final stamp =
          '${now.day}/${now.month} ${now.hour}:${now.minute.toString().padLeft(2, '0')}';
      await (await SharedPreferences.getInstance()).setString(
        _statusKey,
        '$text\nآخر جدولة: $stamp',
      );
    } catch (_) {}
  }

  /// What the last scheduling did, and whether the phone allows notifications.
  static Future<String> status() async {
    if (!supported) return 'التذكيرات تعمل على أندرويد فقط.';
    final lines = <String>[];
    try {
      await _init();
      final allowed = await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
      lines.add(
        allowed == false
            ? 'إذن الإشعارات: مرفوض ❌ (فعّله من إعدادات الهاتف)'
            : 'إذن الإشعارات: مسموح ✅',
      );
      final pending = await _plugin.pendingNotificationRequests();
      lines.add('المجدولة الآن: ${pending.length}');
    } catch (error) {
      lines.add('تعذّر الفحص: $error');
    }
    try {
      final saved = (await SharedPreferences.getInstance()).getString(
        _statusKey,
      );
      lines.add(saved ?? 'لم تُجدول بعد.');
    } catch (_) {}
    return lines.join('\n');
  }

  /// Test from the status dialog: one notification at once and one after a
  /// minute through the same alarm route the real reminders use.
  static Future<String> test() async {
    if (!supported) return 'التذكيرات تعمل على أندرويد فقط.';
    try {
      await _init();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'play_reminders',
          'تذكير باللعب',
          channelDescription: 'تذكير لطيف إذا غبت عن القلعة.',
          icon: 'ic_notification',
          color: Color(0xFFE9BD66),
        ),
      );
      await _plugin.show(
        id: 98,
        title: 'اختبار 1: فوري 🔔',
        body: 'إذا شفت هاد، الإشعارات شغالة.',
        notificationDetails: details,
      );
      await _plugin.zonedSchedule(
        id: 99,
        scheduledDate: tz.TZDateTime.now(tz.UTC)
            .add(const Duration(minutes: 1)),
        title: 'اختبار 2: مجدول ⏰',
        body: 'هاد وصل عبر المنبّه، مثل التذكيرات الحقيقية.',
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return 'تم ✅ الأول فوري والثاني بعد دقيقة تقريبًا (أغلق اللعبة وانتظر).';
    } catch (error) {
      return 'فشل الاختبار ❌: $error';
    }
  }

  static Future<void> setEnabled(bool on) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {}
    if (on) {
      await visit();
    } else if (supported && _ready) {
      await _plugin.cancelAll();
    }
  }
}

/// Bell on the home screen: turns the play reminders on or off.
class ReminderToggleButton extends StatefulWidget {
  const ReminderToggleButton({super.key});
  @override
  State<ReminderToggleButton> createState() => _ReminderToggleButtonState();
}

class _ReminderToggleButtonState extends State<ReminderToggleButton> {
  bool _on = true;

  @override
  void initState() {
    super.initState();
    Reminders.enabled().then((on) {
      if (mounted) setState(() => _on = on);
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    // Long press: what the reminders did last (for finding why none came).
    onLongPress: () async {
      final text = await Reminders.status();
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('حالة التذكيرات'),
          content: Text(text),
          actions: [
            TextButton(
              key: const ValueKey('reminders-test'),
              onPressed: () async {
                final result = await Reminders.test();
                if (!context.mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(result)));
              },
              child: const Text('اختبار الإشعار 🔔'),
            ),
          ],
        ),
      );
    },
    child: IconButton(
      key: const ValueKey('reminders'),
      // No tooltip here: its own long press would swallow the long press
      // of the status dialog above.
      onPressed: () async {
        final on = !_on;
        setState(() => _on = on);
        await Reminders.setEnabled(on);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              on
                  ? 'سنذكّرك بتحدّي اليوم وإذا غبت عن القلعة 🔔'
                  : 'لن تصلك تذكيرات باللعب.',
            ),
          ),
        );
      },
      icon: Icon(_on ? Icons.notifications_active : Icons.notifications_off),
    ),
  );
}
