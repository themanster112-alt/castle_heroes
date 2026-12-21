import 'package:flutter/material.dart';

import 'ads.dart';
import 'premium.dart';

/// How a helper of a journey game is paid for.
///
/// The helper button stays one button. When a rewarded ad is ready, pressing
/// it asks: use the helper at its cost, or watch a short ad and get it free.
/// Without a ready ad the helper works at its cost at once; in the paid
/// version it is always free (the player never sees ads there).
class HelperChoice {
  /// true: free (ad watched, or the paid version); false: at its [cost];
  /// null: the player gave up (cancelled, or closed the ad too early).
  static Future<bool?> ask(BuildContext context, String cost) async {
    if (Premium.owned.value) return true;
    if (!GameAds.rewardedReady) return false;
    final way = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          key: const ValueKey('helper-choice'),
          title: const Text('مساعدة'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'كيف تريد المساعدة؟',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('helper-choice-pay'),
                  onPressed: () => Navigator.pop(context, 'pay'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'استخدمها ($cost)',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  key: const ValueKey('helper-choice-ad'),
                  onPressed: () => Navigator.pop(context, 'ad'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '🎬 شاهد إعلانًا قصيرًا\nواحصل عليها مجانًا',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                TextButton(
                  key: const ValueKey('helper-choice-cancel'),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return switch (way) {
      'pay' => false,
      'ad' => await GameAds.showRewarded() ? true : null,
      _ => null,
    };
  }
}
