import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class OnlineFirebaseOptions {
  static Future<FirebaseApp>? _app;

  /// The online project as the DEFAULT Firebase app. On Android, Firestore's
  /// method channel looks up the default app even for instanceFor(app:), so
  /// a named-only app fails there with "no-app" (web does not notice).
  /// Shared by the online service and the account code, created once.
  static Future<FirebaseApp> app() =>
      _app ??= _create().catchError((Object error) {
        _app = null;
        throw error;
      });

  static Future<FirebaseApp> _create() async {
    if (Firebase.apps.any((app) => app.name == defaultFirebaseAppName)) {
      return Firebase.app();
    }
    return Firebase.initializeApp(options: current)
        .timeout(const Duration(seconds: 20));
  }

  static FirebaseOptions get current =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? android
      : web;
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyAnmWUfm7m0ixkQxFQaxN9qNPr3BvxlqbY',
    appId: '1:1091533671519:android:c85fc8ad6bdfd8e9b89fea',
    messagingSenderId: '1091533671519',
    projectId: 'castle-heroes-online-20261021',
    storageBucket: 'castle-heroes-online-20261021.firebasestorage.app',
  );
  static const web = FirebaseOptions(
    apiKey: 'AIzaSyBYSKPsrLoL7hoJeDQmq-111CZtB42C5zM',
    appId: '1:1091533671519:web:3b11ffc789db2abab89fea',
    messagingSenderId: '1091533671519',
    projectId: 'castle-heroes-online-20261021',
    authDomain: 'castle-heroes-online-20261021.firebaseapp.com',
    storageBucket: 'castle-heroes-online-20261021.firebasestorage.app',
  );
}
