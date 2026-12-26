import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'castle_character.dart';
import 'journey.dart';
import 'online_firebase_options.dart';
import 'player_profile.dart';
import 'question_history.dart';
import 'race_game.dart' show WarriorAge;

/// Google sign-in on the online Firebase project. A guest who signs in keeps
/// the same online identity: the anonymous account is linked to Google.
class Account {
  static Future<FirebaseApp> _app() => OnlineFirebaseOptions.app();

  /// The web OAuth client of the online project: Android asks Google for an
  /// ID token for it (a public identifier, not a secret).
  static const _webClientId =
      '1091533671519-u1rqu1ecs8d5f428dl4sgnn12qk7gii9.apps.googleusercontent.com';

  /// Android signs in with the phone's own Google accounts (the browser
  /// flow fails on some phones: "Failed to generate/retrieve public
  /// encryption key for Generic IDP flow").
  static bool get _native => !kIsWeb;
  static Future<void>? _googleReady;
  static Future<AuthCredential> _nativeCredential() async {
    await (_googleReady ??= GoogleSignIn.instance.initialize(
      serverClientId: _webClientId,
    ));
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google gave no ID token');
    return GoogleAuthProvider.credential(idToken: idToken);
  }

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
    QuestionHistory.onSaved = (_) {
      // Questions come one at a time: save the list once things are quiet.
      _seenTimer?.cancel();
      _seenTimer = Timer(
        const Duration(seconds: 8),
        () => unawaited(_pushSeen()),
      );
    };
    JourneyProgress.onSaved = () {
      _journeyTimer?.cancel();
      _journeyTimer = Timer(
        const Duration(seconds: 5),
        () => unawaited(_pushJourney()),
      );
    };
    ProfileStore.load().then((profile) {
      if (profile.google) unawaited(pull());
    });
  }

  static Timer? _journeyTimer;

  /// The journey (stage, daily and helper stars) of both age groups.
  static Future<DocumentReference<Map<String, dynamic>>?> _journeyDoc() async =>
      (await _cloudDoc())?.collection('history').doc('journey');

  static Future<void> _pushJourney() async {
    try {
      final doc = await _journeyDoc();
      if (doc == null) return;
      await doc.set({
        for (final age in WarriorAge.values)
          age.name: await JourneyProgress.snapshot(age),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('Journey cloud save failed: $error');
    }
  }

  /// Adds the journey played on the player's other devices.
  static Future<void> _pullJourney() async {
    try {
      final doc = await _journeyDoc();
      if (doc == null) return;
      final data = (await doc.get()).data() ?? const {};
      var behind = data.isEmpty;
      for (final age in WarriorAge.values) {
        final cloud = Map<String, dynamic>.from(data[age.name] as Map? ?? {});
        await JourneyProgress.merge(age, cloud);
        // Send back what this device has and the cloud does not.
        final mine = await JourneyProgress.snapshot(age);
        if ((mine['j'] as List).length > (cloud['j'] as List? ?? []).length ||
            (mine['d'] as Map).length > (cloud['d'] as Map? ?? {}).length ||
            (mine['h'] as Map).length > (cloud['h'] as Map? ?? {}).length) {
          behind = true;
        }
      }
      if (behind) await _pushJourney();
    } catch (error) {
      debugPrint('Journey cloud load failed: $error');
    }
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

  static Timer? _seenTimer;

  /// The cloud keeps the most recent questions only (a document has a size
  /// limit).
  static const seenCloudLimit = 800;

  static Future<DocumentReference<Map<String, dynamic>>?> _seenDoc() async =>
      (await _cloudDoc())?.collection('history').doc('seen');

  static Future<void> _pushSeen() async {
    try {
      final doc = await _seenDoc();
      if (doc == null) return;
      final seen = (await QuestionHistory.load()).seen;
      await doc.set({
        'q': seen.length > seenCloudLimit
            ? seen.sublist(seen.length - seenCloudLimit)
            : seen,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('Question history cloud save failed: $error');
    }
  }

  /// Adds the questions seen on the player's other devices.
  static Future<void> _pullSeen() async {
    try {
      final doc = await _seenDoc();
      if (doc == null) return;
      final cloud = ((await doc.get()).data()?['q'] as List? ?? [])
          .whereType<String>()
          .toList();
      final history = await QuestionHistory.load();
      await history.merge(cloud);
      // Send back what this device adds.
      if (history.seen.length > cloud.length) await _pushSeen();
    } catch (error) {
      debugPrint('Question history cloud load failed: $error');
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
      final rankBefore = journeyRank(profile.stats.journeyStars);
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
          profile.character = CastleCharacter.values
              .firstWhere(
                (c) => c.name == data['character'],
                orElse: () => profile.character,
              )
              .current;
        }
      }
      // Stars from another device may bring a new title: dress the hero.
      final rank = journeyRank(profile.stats.journeyStars);
      if (rank > rankBefore && profile.character.rank < rank) {
        profile.character = CastleCharacter.heroes.firstWhere(
          (c) => c.rank == rank && c.girl == profile.character.girl,
          orElse: () => profile.character,
        );
      }
      await ProfileStore.save(profile);
    } catch (error) {
      debugPrint('Profile cloud load failed: $error');
    }
    await _pullSeen();
    await _pullJourney();
  }

  /// The name to greet a Google player who opens the game again (the
  /// sign-in is kept on the device), or null for guests.
  static Future<String?> returningName() async {
    try {
      final profile = await ProfileStore.load();
      if (!profile.google) return null;
      final auth = await _auth();
      final user =
          auth.currentUser ??
          await auth.authStateChanges().first.timeout(
            const Duration(seconds: 4),
          );
      if (user == null ||
          !user.providerData.any((info) => info.providerId == 'google.com')) {
        return null;
      }
      return profile.name.trim().isNotEmpty
          ? profile.name.trim()
          : (user.displayName ?? '').trim();
    } catch (_) {
      return null;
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
      if (_native) {
        final google = await _nativeCredential();
        credential = current != null && current.isAnonymous
            ? await current.linkWithCredential(google)
            : await auth.signInWithCredential(google);
      } else if (current != null && current.isAnonymous) {
        credential = await current.linkWithPopup(provider);
      } else {
        credential = await auth.signInWithPopup(provider);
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
    if (_native) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    final profile = await ProfileStore.load();
    profile
      ..photoUrl = null
      ..google = false;
    await ProfileStore.save(profile);
  }

  /// Deletes the Google account and everything kept for it: the cloud
  /// profile and badges, the seen questions, the clock entry, the sign-in
  /// itself, and the profile on this device. The device continues as a new
  /// guest. Google may ask the player to choose the account again first.
  static Future<void> deleteAccount() async {
    _seenTimer?.cancel();
    _journeyTimer?.cancel();
    final auth = await _auth();
    final user = auth.currentUser;
    if (user != null) {
      // Sign in again first: if Google is cancelled or fails, nothing has
      // been deleted yet (a half-deleted account keeps its login but loses
      // its data).
      if (!user.isAnonymous) {
        if (kIsWeb) {
          await user.reauthenticateWithPopup(GoogleAuthProvider());
        } else {
          await user.reauthenticateWithCredential(await _nativeCredential());
        }
      }
      final db = FirebaseFirestore.instanceFor(app: await _app());
      final profile = db.collection('profiles').doc(user.uid);
      await profile.collection('history').doc('seen').delete();
      await profile.collection('history').doc('journey').delete();
      await profile.delete();
      await db.collection('clocks').doc(user.uid).delete();
      await user.delete();
    }
    await auth.signOut();
    if (_native) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await ProfileStore.reset();
    await QuestionHistory.clear();
    await JourneyProgress.clear();
  }

  /// Arabic message for a failed sign-in.
  static String error(Object error) {
    if (error is GoogleSignInException) {
      return error.code == GoogleSignInExceptionCode.canceled
          ? 'تم إلغاء تسجيل الدخول.'
          : 'تعذّر تسجيل الدخول (${error.code.name}): ${error.description ?? ''}';
    }
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'operation-not-allowed' =>
          'تسجيل الدخول بحساب Google غير مفعّل بعد في خدمة اللعبة.',
        'popup-closed-by-user' ||
        'web-context-canceled' ||
        'canceled' => 'تم إلغاء تسجيل الدخول.',
        'network-request-failed' => 'تعذّر الاتصال. تأكد من الإنترنت.',
        // An unknown failure shows its details, to find the cause.
        'unknown' => 'تعذّر تسجيل الدخول (unknown): ${error.message ?? ''}',
        _ => 'تعذّر تسجيل الدخول (${error.code}).',
      };
    }
    return 'تعذّر تسجيل الدخول: $error';
  }

  /// Arabic message for a failed account deletion.
  static String deleteError(Object error) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'popup-closed-by-user' ||
        'web-context-canceled' ||
        'canceled' ||
        'user-mismatch' => 'لم يُحذف الحساب: يجب اختيار نفس حساب Google.',
        'network-request-failed' => 'تعذّر الاتصال. تأكد من الإنترنت.',
        _ => 'تعذّر حذف الحساب (${error.code}).',
      };
    }
    return 'تعذّر حذف الحساب. تأكد من الإنترنت وحاول مجددًا.';
  }
}
