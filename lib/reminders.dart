import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Play reminders on the phone. Each visit replaces them with fresh ones
/// counted from now, so they only appear after the player has been away:
/// one day, three days and a week later. Nothing is sent over the internet.
class Reminders {
  static const _key = 'reminders_on_v1';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// After how many days, and what is said.
  static const messages = [
    (1, 'القلعة بانتظارك! 🏰', 'تعال العب مباراة واجمع نقاطًا جديدة.'),
    (3, 'اشتقنا لك يا بطل! ⚔️', 'أسئلة جديدة تنتظرك في القلعة.'),
    (7, 'أوسمة تنتظرك 🏅', 'العب اليوم وابدأ طريقك إلى وسام جديد.'),
  ];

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
  static Future<void> visit() async {
    if (!supported) return;
    try {
      await _init();
      if (!await enabled()) {
        await _plugin.cancelAll();
        return;
      }
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _plugin.cancelAll();
      final now = tz.TZDateTime.now(tz.UTC);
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
    } catch (_) {
      // Reminders are a bonus; the game never stops for them.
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
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('reminders'),
    tooltip: _on ? 'إيقاف التذكير باللعب' : 'تشغيل التذكير باللعب',
    onPressed: () async {
      final on = !_on;
      setState(() => _on = on);
      await Reminders.setEnabled(on);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            on
                ? 'سنذكّرك باللعب إذا غبت عن القلعة 🔔'
                : 'لن تصلك تذكيرات باللعب.',
          ),
        ),
      );
    },
    icon: Icon(_on ? Icons.notifications_active : Icons.notifications_off),
  );
}
