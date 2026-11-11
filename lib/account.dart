import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'castle_character.dart';
import 'online_firebase_options.dart';
import 'player_profile.dart';
import 'race_game.dart' show WarriorAge;

/// Google sign-in on the online Firebase project. A guest who signs in keeps
/// the same online identity: the anonymous account is linked to Google.
class Account {
  static Future<FirebaseApp> _app() async =>
      Firebase.apps.where((app) => app.name == 'online').firstOrNull ??
      await Firebase.initializeApp(
        name: 'online',
        options: OnlineFirebaseOptions.current,
      ).timeout(const Duration(seconds: 20));

  static Future<FirebaseAuth> _auth() async =>
      FirebaseAuth.instanceFor(app: await _app());

  /// The signed-in Google user, or null for guests.
  static Future<User?> _googleUser() async {
    final user = (await _auth()).currentUser;
    final google =
        user != null &&
        user.providerData.any((info) => info.providerId == 'google.com');
    return google ? user : null;
  }

  static Future<DocumentReference<Map<String, dynamic>>?> _cloudDoc() async {
    final user = await _googleUser();
    if (user == null) return null;
    return FirebaseFirestore.instanceFor(app: await _app())
        .collection('profiles')
        .doc(user.uid);
  }

  /// Keeps a Google player's profile and badges in the cloud, so they return
  /// on a new device. Guests stay on the device only. Call once at start-up.
  static void startSync() {
    ProfileStore.onSaved = (profile) => unawaited(_push(profile));
    ProfileStore.load().then((profile) {
      if (profile.google) unawaited(pull());
    });
  }

  static Future<void> _push(PlayerProfile profile) async {
    try {
      final doc = await _cloudDoc();
      if (doc == null) return;
      final name = profile.name.trim();
      await doc.set({
        'name': name.length > 20 ? name.substring(0, 20) : name,
        'age': profile.age?.name ?? '',
        'character': profile.character.name,
        'stats': profile.stats.toJson(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('Profile cloud save failed: $error');
    }
  }

  /// Merges the cloud copy into this device (each counter keeps the larger
  /// value), then saves the result on both.
  static Future<void> pull() async {
    try {
      final doc = await _cloudDoc();
      if (doc == null) return;
      final data = (await doc.get()).data();
      final profile = await ProfileStore.load();
      if (data != null) {
        profile.stats.merge(
          PlayerStats.fromJson(
            Map<String, dynamic>.from(data['stats'] as Map? ?? {}),
          ),
        );
        if (!profile.isSet) {
          profile.name = data['name'] as String? ?? '';
          profile.age = WarriorAge.values
              .where((age) => age.name == data['age'])
              .firstOrNull;
          profile.character = CastleCharacter.values.firstWhere(
            (c) => c.name == data['character'],
            orElse: () => profile.character,
          );
        }
      }
      await ProfileStore.save(profile);
    } catch (error) {
      debugPrint('Profile cloud load failed: $error');
    }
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
    var profile = await ProfileStore.load();
    profile.photoUrl = user.photoURL;
    profile.google = true;
    await ProfileStore.save(profile);
    // A returning player gets their saved name and badges back first.
    await pull();
    profile = await ProfileStore.load();
    final name = (user.displayName ?? '').trim();
    if (!profile.isSet && name.isNotEmpty) {
      profile.name = name.length > 20 ? name.substring(0, 20) : name;
      await ProfileStore.save(profile);
    }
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
