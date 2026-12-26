import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The paid version: one purchase that removes the ads and lets the player
/// choose the question sections. Google Play keeps the purchase with the
/// player's Play account, so "restore" brings it back on a new phone.
class Premium {
  /// The product to create in Play Console (one-time, not consumable).
  static const productId = 'castle_heroes_premium';
  static const _key = 'premium_owned_v1';

  /// True once the player owns the paid version.
  static final owned = ValueNotifier<bool>(false);

  /// Official builds sent to the store before the Play product exists hide
  /// the purchase button and the sections row: --dart-define=HIDE_PURCHASE=true
  static const hidden = bool.fromEnvironment('HIDE_PURCHASE');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// Tests and the owner's own builds can force the paid version on.
  static const _force = bool.fromEnvironment('PREMIUM_TEST');

  static StreamSubscription<List<PurchaseDetails>>? _subscription;
  static ProductDetails? _product;

  /// The price as the store shows it (null until it loads).
  static String? get price => _product?.price;
  static bool get available => _product != null;

  /// Message of the last failure, for the dialog.
  static String? lastError;

  static Future<void> start() async {
    if (_force) {
      owned.value = true;
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    owned.value = prefs.getBool(_key) ?? false;
    if (!supported || _subscription != null) return;
    try {
      final store = InAppPurchase.instance;
      _subscription = store.purchaseStream.listen(
        (purchases) => unawaited(_onPurchases(purchases)),
        onError: (Object error) => lastError = '$error',
      );
      if (!await store.isAvailable()) return;
      final found = await store.queryProductDetails({productId});
      _product = found.productDetails.firstOrNull;
      // A phone that already owns it is told so at start-up.
      await store.restorePurchases();
    } catch (error) {
      debugPrint('Purchases unavailable: $error');
    }
  }

  static Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID != productId) continue;
      switch (purchase.status) {
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          await _save(true);
        case PurchaseStatus.error:
          lastError = purchase.error?.message;
        case PurchaseStatus.pending || PurchaseStatus.canceled:
          break;
      }
      if (purchase.pendingCompletePurchase) {
        await InAppPurchase.instance.completePurchase(purchase);
      }
    }
  }

  static Future<void> _save(bool value) async {
    owned.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }

  /// Opens Google Play's purchase sheet.
  static Future<bool> buy() async {
    final product = _product;
    if (product == null) return false;
    lastError = null;
    return InAppPurchase.instance.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  static Future<void> restore() async {
    lastError = null;
    if (supported) await InAppPurchase.instance.restorePurchases();
  }
}

/// A whole number typed with Western or Arabic-Indic digits (٣٥ or ۳۵), else
/// null.
int? parseDigits(String text) {
  final western = text.trim().replaceAllMapped(
    RegExp('[\u0660-\u0669\u06F0-\u06F9]'),
    (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
    },
  );
  return int.tryParse(western);
}

/// A question only a grown-up can answer, before anything that costs money or
/// signs in. Returns true when it was answered right.
Future<bool> askParent(BuildContext context, {Random? random}) async {
  final rng = random ?? Random();
  // An addition of two-digit numbers: a young child cannot do it, a parent can.
  final a = 13 + rng.nextInt(17), b = 12 + rng.nextInt(8);
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('parent-gate'),
      title: const Text('للكبار فقط'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('اطلب من أحد والديك حلّ هذه المسألة:'),
          const SizedBox(height: 12),
          Text(
            '$a + $b = ؟',
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          TextField(
            key: const ValueKey('parent-answer'),
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            autofocus: true,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const ValueKey('parent-ok'),
          onPressed: () => Navigator.pop(
            context,
            parseDigits(controller.text) == a + b,
          ),
          child: const Text('متابعة'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The "no ads" dialog: what the paid version gives, the price, buy and
/// restore.
Future<void> showPremiumDialog(BuildContext context) async {
  if (Premium.owned.value) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('النسخة المدفوعة ✓'),
        content: const Text(
          'شكرًا لدعمك! الإعلانات متوقفة، ويمكنك اختيار أقسام الأسئلة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
    return;
  }
  if (!await askParent(context) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => ValueListenableBuilder<bool>(
      valueListenable: Premium.owned,
      builder: (context, owned, _) => AlertDialog(
        key: const ValueKey('premium-dialog'),
        title: const Text('النسخة المدفوعة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('• بدون أي إعلانات'),
            const Text('• اختيار أقسام الأسئلة في لعب القلعة'),
            const SizedBox(height: 10),
            const Text('دفعة واحدة، بدون اشتراك.'),
            if (!Premium.supported)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('الشراء متاح من تطبيق أندرويد.'),
              )
            else if (!Premium.available)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('المتجر غير جاهز الآن. حاول لاحقًا.'),
              ),
            if (owned)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('تم التفعيل ✓'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Premium.supported ? Premium.restore : null,
            child: const Text('استعادة الشراء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
          FilledButton(
            key: const ValueKey('premium-buy'),
            onPressed: !owned && Premium.available ? Premium.buy : null,
            child: Text(
              Premium.price == null ? 'اشترِ' : 'اشترِ ${Premium.price}',
            ),
          ),
        ],
      ),
    ),
  );
}
