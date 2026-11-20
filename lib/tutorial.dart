import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'race_game.dart' show raceGold;

/// A short "how to play" shown the first time a castle match opens, and
/// again from the ❓ button. Four cards, swipe or tap "التالي".
class CastleTutorial {
  static const _seenKey = 'castle_tutorial_seen_v1';

  /// Tests turn the automatic first-time display off.
  static bool autoShow = true;

  /// Once per mode: solo (the original key), local multiplayer and online
  /// each show it the first time they open.
  static Future<void> showIfFirstTime(
    BuildContext context, {
    String mode = 'solo',
  }) async {
    if (!autoShow) return;
    final key = mode == 'solo' ? _seenKey : 'castle_tutorial_seen_${mode}_v1';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(key) ?? false) return;
      await prefs.setBool(key, true);
    } catch (_) {
      return;
    }
    if (context.mounted) await show(context);
  }

  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => const _TutorialDialog(),
  );
}

class _TutorialDialog extends StatefulWidget {
  const _TutorialDialog();

  @override
  State<_TutorialDialog> createState() => _TutorialDialogState();
}

class _TutorialDialogState extends State<_TutorialDialog> {
  final _pages = PageController();
  int _page = 0;

  static const _steps = [
    (
      '🏰',
      'هذه قلعتك',
      'اضغط على أي قطعة عليها دائرة لتحصل على سؤال. الجواب الصحيح يلوّن القطعة بألوانك، والخطأ يشقّها.',
    ),
    (
      '🟢🟡🔴',
      'سهل، متوسط، صعب',
      'القطع السفلية سهلة (10 نقاط)، والوسطى متوسطة (20)، والعليا صعبة (30). القفل 🔒 ينفتح عندما تجيب عن أسئلة أسهل منه.',
    ),
    (
      '💣✂️⏳💰',
      'وسائل المساعدة',
      'تحت قلعتك على العشب: القذيفة المضاعفة، وسرقة الغنيمة عندما يخطئ خصمك. وداخل السؤال: حذف إجابة ووقت إضافي. كل وسيلة مرة واحدة.',
    ),
    (
      '🏆',
      'من يحتل القلعة؟',
      'كل قطعة تُلعب مرة واحدة. عندما تنتهي القطع، صاحب النقاط الأعلى تصبح القلعة كلها بلونه! وفي التعادل: سؤال الحسم ⚡',
    ),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _steps.length - 1) {
      Navigator.pop(context);
      return;
    }
    _pages.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('castle-tutorial'),
    backgroundColor: const Color(0xFF151F33),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: raceGold, width: 2),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: PageView(
                controller: _pages,
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  for (final (icon, title, body) in _steps)
                    SingleChildScrollView(
                      child: Column(
                        children: [
                          Text(icon, style: const TextStyle(fontSize: 52)),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: raceGold,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            body,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 17, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? raceGold : Colors.white30,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('تخطَّ'),
                ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('tutorial-next'),
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: raceGold,
                    foregroundColor: const Color(0xFF21170D),
                  ),
                  child: Text(
                    _page == _steps.length - 1 ? 'يلّا نلعب!' : 'التالي',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// The first question ever: a short card on the two helpers of the question
/// ("حذف إجابة" and "وقت إضافي"). The question's clock waits for it.
class HelpersTip {
  static const _seenKey = 'helpers_tip_seen_v1';

  static Future<void> showIfFirstTime(
    BuildContext context, {
    required int lane,
  }) async {
    if (!CastleTutorial.autoShow) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_seenKey) ?? false) return;
      await prefs.setBool(_seenKey, true);
    } catch (_) {
      return;
    }
    if (!context.mounted) return;
    final color = lane == 0 ? 'blue' : 'red';
    Widget helper(String asset, String title, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Image.asset(
            'assets/helpers/${asset}_$color.png',
            width: 56,
            height: 56,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$title\n',
                    style: const TextStyle(
                      color: raceGold,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        key: const ValueKey('helpers-tip'),
        title: const Text('🛟 وسائل المساعدة', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'في أسفل ورقة السؤال وسيلتان تساعدانك، كل واحدة مرة واحدة في المباراة:',
            ),
            const SizedBox(height: 8),
            helper('eliminate', 'حذف إجابة', 'يحذف إجابة خاطئة واحدة.'),
            helper(
              'extra_time',
              'وقت إضافي',
              'يعيد عدّاد السؤال إلى 20 ثانية.',
            ),
            const SizedBox(height: 8),
            const Text(
              '⏸ وقت السؤال متوقف حتى تضغط «فهمت».',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            key: const ValueKey('helpers-tip-ok'),
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: raceGold,
              foregroundColor: const Color(0xFF21170D),
            ),
            child: const Text('فهمت، لنبدأ!', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}
