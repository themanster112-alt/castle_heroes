import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'online_firebase_options.dart';
import 'player_profile.dart';

/// Google sign-in on the online Firebase project. A guest who signs in keeps
/// the same online identity: the anonymous account is linked to Google.
class Account {
  static Future<FirebaseAuth> _auth() async {
    final app =
        Firebase.apps.where((app) => app.name == 'online').firstOrNull ??
        await Firebase.initializeApp(
          name: 'online',
          options: OnlineFirebaseOptions.current,
        ).timeout(const Duration(seconds: 20));
    return FirebaseAuth.instanceFor(app: app);
  }

  /// Signs in with Google and fills the profile from the account.
  /// Returns the display name.
  static Future<String> signInWithGoogle() async {
    final auth = await _auth();
    final provider = GoogleAuthProvider();
    final current = auth.currentUser;
    UserCredential credential;
    try {
      if (current != null && current.isAnonymous) {
        credential = kIsWeb
            ? await current.linkWithPopup(provider)
            : await current.linkWithProvider(provider);
      } else {
        credential = kIsWeb
            ? await auth.signInWithPopup(provider)
            : await auth.signInWithProvider(provider);
      }
    } on FirebaseAuthException catch (error) {
      // The Google account already belongs to another (earlier) identity,
      // e.g. from another device: sign in to that one instead.
      if (error.code == 'credential-already-in-use' &&
          error.credential != null) {
        credential = await auth.signInWithCredential(error.credential!);
      } else {
        rethrow;
      }
    }
    final user = credential.user!;
    final profile = await ProfileStore.load();
    final name = (user.displayName ?? '').trim();
    if (!profile.isSet && name.isNotEmpty) {
      profile.name = name.length > 20 ? name.substring(0, 20) : name;
    }
    profile.photoUrl = user.photoURL;
    profile.google = true;
    await ProfileStore.save(profile);
    return profile.name;
  }

  /// Signs out of Google; the device continues as a guest. Badges stay on
  /// this device.
  static Future<void> signOut() async {
    final auth = await _auth();
    await auth.signOut();
    final profile = await ProfileStore.load();
    profile
      ..photoUrl = null
      ..google = false;
    await ProfileStore.save(profile);
  }

  /// Arabic message for a failed sign-in.
  static String error(Object error) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'operation-not-allowed' =>
          'تسجيل الدخول بحساب Google غير مفعّل بعد في خدمة اللعبة.',
        'popup-closed-by-user' ||
        'web-context-canceled' ||
        'canceled' => 'تم إلغاء تسجيل الدخول.',
        'network-request-failed' => 'تعذّر الاتصال. تأكد من الإنترنت.',
        _ => 'تعذّر تسجيل الدخول (${error.code}).',
      };
    }
    return 'تعذّر تسجيل الدخول. حاول مجددًا.';
  }
}
