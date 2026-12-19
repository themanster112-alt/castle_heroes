import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import 'online_firebase_options.dart';

/// A handful of anonymous counters (Firebase Analytics, Android only) to see
/// where players stop. No names, no ages as text, no advertising id, no
/// personalised ads: the app is for children. Every call is safe to make
/// anywhere: before start-up, on the web and in tests it does nothing.
abstract final class Telemetry {
  static FirebaseAnalytics? _analytics;

  static Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final app = await OnlineFirebaseOptions.app();
      final analytics = FirebaseAnalytics.instanceFor(app: app);
      await analytics.setAnalyticsCollectionEnabled(true);
      _analytics = analytics;
    } catch (error) {
      debugPrint('Analytics unavailable: $error');
    }
  }

  /// Event names and parameters are fixed, short and non-personal.
  static void log(String name, [Map<String, Object>? parameters]) {
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(
      analytics
          .logEvent(name: name, parameters: parameters)
          .catchError((Object _) {}),
    );
  }
}
