import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "نسخة جديدة": when Google Play has a newer version of the game, asks the
/// player (at most once a day) to update; Play then updates in place.
/// Android installs from Google Play only; elsewhere nothing happens.
class AppUpdate {
  static const _key = 'update_asked_day_v1';

  static Future<void> check(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      if (prefs.getString(_key) == today) return;
      await prefs.setString(_key, today);
      if (!context.mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('app-update'),
          title: const Text('🎁 نسخة جديدة من أبطال القلعة'),
          content: const Text(
            'في نسخة أجدد من اللعبة فيها أشياء جديدة وإصلاحات. حدّثها الآن؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لاحقًا'),
            ),
            FilledButton(
              key: const ValueKey('app-update-now'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حدّث الآن'),
            ),
          ],
        ),
      );
      if (yes != true) return;
      if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
      } else if (info.flexibleUpdateAllowed) {
        await InAppUpdate.startFlexibleUpdate();
        await InAppUpdate.completeFlexibleUpdate();
      }
    } catch (error) {
      // Not installed from Google Play, or no connection: nothing to do.
      debugPrint('Update check: $error');
    }
  }
}
