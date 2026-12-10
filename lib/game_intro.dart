import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey.dart';
import 'race_game.dart' show raceGold;

/// A short explanation of a new game, shown the first time the player meets
/// it (and again from the ? button of the game).
abstract final class GameIntro {
  /// Tests turn it off so no dialog waits for a tap.
  static bool enabled = true;

  static const how = {
    StageKind.vault:
        'لكل خزنة رمز سري، والرمز هو جواب السؤال المكتوب فوقها.\n'
        'الجواب دائمًا رقم: اضبطه بالزرين + و− ثم اضغط «افتح الخزنة».\n'
        'تقول لك الخزنة إن كان الرمز أكبر أو أصغر.\n'
        'لديك 3 محاولات لكل خزنة.',
    StageKind.plurals:
        'ستظهر لك كلمات، مثل «جبل». أول ثلاث تسألك عن جمعها (جبال)\n'
        'وآخر ثلاث عن تصغيرها (جبيل).\n'
        'ركّب الجواب بضغط الحروف بالترتيب، ثم اضغط «تحقّق».\n'
        'انتبه: بين الحروف حروف زائدة ليست منه!\n'
        'لديك محاولة واحدة لكل كلمة: الصحيحة تكسب نقاطها، والخاطئة تخسرها.\n'
        'وزر 💡 يضع لك حرفًا لكنه ينقص نقطة.',
    StageKind.antonyms:
        'ستظهر كلمتان معًا. إن كانتا ضدّين (مثل: حار وبارد) اضغط ✓،\n'
        'وإن لم تكونا ضدّين اضغط ✗.\n'
        'انتبه للفخاخ، ولكل سؤال وقت قصير!',
  };

  /// A one-off tip with a title (when the player keeps failing a stage).
  static Future<void> tip(
    BuildContext context,
    String title,
    String text,
  ) async {
    if (!enabled || !context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF10192E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: raceGold, width: 2),
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(color: raceGold),
        ),
        content: Text(
          text,
          key: const ValueKey('game-tip-text'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            height: 1.6,
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('game-tip-go'),
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: raceGold,
              foregroundColor: const Color(0xFF21170D),
              minimumSize: const Size.fromHeight(46),
            ),
            child: const Text('هيا نحاول', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }

  static String _key(StageKind kind) => 'game_intro_v1_${kind.name}';

  /// Shows the explanation when [force], or when the player has not seen it.
  static Future<void> show(
    BuildContext context,
    StageKind kind, {
    bool force = false,
  }) async {
    final text = how[kind];
    if (!enabled || text == null) return;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (!force && (prefs.getBool(_key(kind)) ?? false)) return;
      await prefs.setBool(_key(kind), true);
    } catch (_) {
      if (!force) return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF10192E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: raceGold, width: 2),
        ),
        title: Text(
          '${kind.emoji} ${kind.title}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: raceGold),
        ),
        content: Text(
          text,
          key: const ValueKey('game-intro-text'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            height: 1.6,
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('game-intro-go'),
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: raceGold,
              foregroundColor: const Color(0xFF21170D),
              minimumSize: const Size.fromHeight(46),
            ),
            child: const Text('فهمت، ابدأ', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}
