import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';

import 'online_match.dart';
import 'question_history.dart';
import 'online_firebase_options.dart';
import 'race_game.dart';
import 'server_clock.dart';

/// A public room shown in the lobby list.
class PublicRoom {
  final String code, hostName;
  final int hostAge, hostCharacter;
  const PublicRoom(this.code, this.hostName, this.hostAge, this.hostCharacter);
  factory PublicRoom.fromDoc(String code, Map<String, dynamic> data) {
    final host = Map<String, dynamic>.from((data['players'] as List).first);
    return PublicRoom(
      code,
      host['name'] as String,
      host['age'] as int,
      host['character'] as int,
    );
  }
}

/// The room was opened with other question banks than this device holds
/// (one of the two loaded them before an update).
class BankMismatch extends StateError {
  BankMismatch()
    : super(
        'أسئلة اللعبة تحدّثت. أغلق اللعبة وافتحها على الجهازين ثم حاول مجددًا.',
      );
}

/// The room code asked for (TV mode) is already used by another room.
class RoomTaken extends StateError {
  RoomTaken() : super('كود الغرفة مستخدم');
}

class OnlineService {
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final List<List<RaceQuestion>> banks;
  final String bankVersion;
  final ServerClock clock = ServerClock();
  bool _syncingClock = false;
  OnlineService(this.db, this.auth, this.banks, this.bankVersion);
  String get uid => auth.currentUser!.uid;
  CollectionReference<Map<String, dynamic>> get rooms => db.collection('rooms');

  static Future<OnlineService>? _connection;
  static final Set<String> _configuredApps = {};

  /// [fresh] reloads the question banks (the other player has a newer one).
  static Future<OnlineService> connect({bool fresh = false}) {
    if (fresh) _connection = null;
    return _connection ??= _connect().catchError((Object error) {
      _connection = null;
      throw error;
    });
  }

  /// The identity of the two banks: both players must hold the same one, and
  /// the server knows it as the catalog "protocol-hash".
  /// tools/publish_online_catalog.cjs computes the same value from data/.
  static String versionOf(List<List<RaceQuestion>> banks) {
    var hash = 0x811c9dc5;
    for (final bank in banks) {
      for (final q in bank) {
        final line = [
          q.id,
          q.text,
          q.options.join('\u0002'),
          q.answer,
          q.level ?? 0,
          q.flagUrl ?? '',
          q.explanation ?? '',
        ].join('\u0001');
        for (final byte in utf8.encode('$line\n')) {
          // Stays below JavaScript's exact-integer limit on web and matches native Dart.
          hash = (hash * 31 + byte) % 2147483647;
        }
      }
    }
    return '${OnlineMatch.version}-${hash.toRadixString(16)}';
  }

  /// The catalog version a room of [protocol] uses: the same bank hash under
  /// that protocol's number.
  String versionFor(int protocol) =>
      '$protocol-${bankVersion.substring(bankVersion.indexOf('-') + 1)}';

  /// A seed for a tournament's quick match with no surprise stone: the rules
  /// derive the two surprise stones from the seed (seed % 14 + 1 and
  /// seed ~/ 14 % 14 + 1), so both are put on stones the quick match never
  /// plays (1-4 and 14).
  static int quickSeed(Random random) {
    const idle = [0, 1, 2, 3, 13];
    final lane0 = idle[random.nextInt(idle.length)];
    final lane1 = idle[random.nextInt(idle.length)];
    return (14 * (random.nextInt(10000000)) + lane1) * 14 + lane0;
  }

  /// Both devices replay the match on the same list, so its order is fixed.
  static List<RaceQuestion> _ordered(List<RaceQuestion> bank) =>
      [...bank]..sort((a, b) => a.number.compareTo(b.number));

  static Future<List<List<RaceQuestion>>> _bundledBanks() async => [
    for (final name in ['children_questions', 'adults_questions'])
      _ordered(
        (jsonDecode(await rootBundle.loadString('data/$name.json')) as List)
            .map((q) => RaceQuestion.fromJson(Map<String, dynamic>.from(q)))
            .toList(),
      ),
  ];

  static Future<OnlineService> _connect() async {
    final app = await OnlineFirebaseOptions.app();
    final auth = FirebaseAuth.instanceFor(app: app);
    if (auth.currentUser == null) {
      await auth.signInAnonymously().timeout(const Duration(seconds: 20));
    }
    final db = FirebaseFirestore.instanceFor(app: app);
    if (_configuredApps.add(app.name)) {
      db.settings = const Settings(persistenceEnabled: true);
    }
    // The banks come from the internet (as in solo play), so new questions
    // reach online play without a new app. The copy inside the app is used
    // when they cannot be loaded, or when the server does not know them yet.
    var banks = await _bundledBanks();
    try {
      const repository = QuestionRepository();
      final loaded = [
        for (final age in WarriorAge.values) await repository.load(age),
      ];
      if (loaded.every((bank) => !bank.offline)) {
        final fresh = [for (final bank in loaded) _ordered(bank.questions)];
        final known = await db
            .doc('online_catalog/${versionOf(fresh)}')
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 10));
        if (known.exists) banks = fresh;
      }
    } catch (_) {
      // Keep the bundled banks.
    }
    final service = OnlineService(db, auth, banks, versionOf(banks));
    await service.syncClock();
    return service;
  }

  /// Finished rooms keep the players' game names; they are removed this long
  /// after creation (a Firestore TTL policy on "expireAt").
  static const roomLifetime = Duration(days: 15);

  /// The server time when known, else the device time.
  DateTime _now() {
    try {
      return clock.now;
    } catch (_) {
      return DateTime.now();
    }
  }

  Future<void> syncClock() async {
    if (_syncingClock) return;
    _syncingClock = true;
    final watch = Stopwatch()..start();
    try {
      final ref = db.collection('clocks').doc(uid);
      await ref
          .set({'at': FieldValue.serverTimestamp()})
          .timeout(const Duration(seconds: 10));
      final snapshot = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      clock.synchronize(
        (snapshot.data()!['at'] as Timestamp).toDate(),
        roundTrip: watch.elapsed,
      );
    } finally {
      _syncingClock = false;
    }
  }

  DateTime? deadline(Map<String, dynamic> data) {
    final start = data['phaseStartedAt'] as Timestamp?;
    return start?.toDate().add(Duration(seconds: data['phaseSeconds'] as int));
  }

  DateTime expiry(Map<String, dynamic> data) =>
      ((data['startedAt'] ?? data['createdAt']) as Timestamp).toDate().add(
        data['startedAt'] == null
            ? const Duration(minutes: 30)
            : const Duration(hours: 3),
      );

  /// Open public invitations, newest first. Expired ones are filtered here
  /// because Firestore cannot compare against the server clock in a query.
  Stream<List<PublicRoom>> publicRooms() => rooms
      .where('visibility', isEqualTo: 'public')
      .where('status', isEqualTo: 'waiting')
      .where(
        'createdAt',
        isGreaterThan: Timestamp.fromDate(
          clock.now.subtract(const Duration(minutes: 30)),
        ),
      )
      .orderBy('createdAt', descending: true)
      .limit(30)
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            if (doc.data()['version'] == bankVersion &&
                doc.data()['createdAt'] is Timestamp &&
                expiry(doc.data()).isAfter(clock.now) &&
                (doc.data()['players'] as List).length == 1 &&
                (doc.data()['players'] as List).first['uid'] != uid)
              PublicRoom.fromDoc(doc.id, doc.data()),
        ],
      );

  Future<String> create(
    Map<String, dynamic> profile, {
    bool public = false,
    // TV mode: the room takes the code the TV already shows (one try).
    String? fixedCode,
    // A tournament match: nine stones, no easy ones (protocol 6).
    bool quick = false,
  }) async {
    final random = Random.secure();
    var denied = 0;
    for (var attempt = 0; attempt < (fixedCode == null ? 12 : 1); attempt++) {
      final code = fixedCode ?? (10000 + random.nextInt(90000)).toString();
      final created = await db
          .runTransaction<bool>((tx) async {
            final ref = rooms.doc(code);
            if ((await tx.get(ref)).exists) return false;
            tx.set(ref, {
              'players': [
                {...profile, 'uid': uid},
              ],
              'status': 'waiting',
              'protocol': quick
                  ? OnlineMatch.quickVersion
                  : OnlineMatch.version,
              'version': quick
                  ? versionFor(OnlineMatch.quickVersion)
                  : bankVersion,
              'seed': quick ? quickSeed(random) : random.nextInt(0x7fffffff),
              'events': <String, dynamic>{},
              'revision': 0,
              'phase': 'waiting',
              'turnUid': uid,
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
              // Firestore deletes the room by itself after this (privacy).
              'expireAt': Timestamp.fromDate(_now().add(roomLifetime)),
              'startedAt': null,
              'phaseStartedAt': null,
              'phaseSeconds': 0,
              'state': null,
              'visibility': public ? 'public' : 'private',
            });
            return true;
          })
          .catchError((Object error) {
            // Private claimed rooms cannot be read by a new host. Treat a denied
            // collision probe as an occupied code and try another random code.
            if (error is FirebaseException &&
                error.code == 'permission-denied') {
              denied++;
              return false;
            }
            throw error;
          });
      if (created) return code;
    }
    if (fixedCode != null) throw RoomTaken();
    // Every try refused: almost surely this app is newer or older than the
    // server, not twelve taken codes in a row.
    if (denied == 12) {
      throw StateError(
        'السيرفر رفض إنشاء الغرفة. غالبًا نسخة اللعبة تحتاج تحديثًا، حدّث الصفحة أو التطبيق.',
      );
    }
    throw StateError('تعذّر حجز كود غرفة، حاول مجددًا');
  }

  // ---- TV mode (web): a TV shows the match, the phones are the players.

  /// The TV opens a display session on a free room code and returns it.
  Future<String> openTvSession() async {
    final random = Random.secure();
    for (var attempt = 0; attempt < 12; attempt++) {
      final code = (10000 + random.nextInt(90000)).toString();
      try {
        // A code that already has a room cannot be read: take another.
        final taken = (await rooms.doc(code).get()).exists;
        if (taken) continue;
        await db.collection('tv_sessions').doc(code).set({
          'viewer': uid,
          'createdAt': FieldValue.serverTimestamp(),
          'expireAt': Timestamp.fromDate(_now().add(const Duration(hours: 6))),
        });
        return code;
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
      }
    }
    throw StateError('تعذّر فتح جلسة التلفزيون، حاول مجددًا');
  }

  /// The TV reads the room (never writes). It sees nothing until the room's
  /// host has claimed the session.
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchRoom(String code) =>
      rooms.doc(code).snapshots();

  /// A phone scanned the TV's code: the first one opens the room under that
  /// code and claims the session, the second one joins it.
  Future<void> tvEnter(
    String code,
    Map<String, dynamic> profile, {
    bool quick = false,
  }) async {
    try {
      await create(profile, fixedCode: code, quick: quick);
      // The TV may read the room from now on (a missing session only means
      // there is no TV: the phones play on).
      try {
        await db.collection('tv_sessions').doc(code).update({'host': uid});
      } on FirebaseException catch (_) {}
    } on RoomTaken {
      await join(code, profile);
    }
  }

  // ---- TV tournament (web, four players)

  DocumentReference<Map<String, dynamic>> _tournament(String code) =>
      db.collection('tv_tournaments').doc(code);

  /// The TV opens a tournament lobby on a free code and returns it.
  Future<String> openTournament() async {
    final random = Random.secure();
    for (var attempt = 0; attempt < 12; attempt++) {
      final code = (10000 + random.nextInt(90000)).toString();
      try {
        if ((await _tournament(code).get()).exists) continue;
        await _tournament(code).set({
          'viewer': uid,
          'createdAt': FieldValue.serverTimestamp(),
          'expireAt': Timestamp.fromDate(_now().add(const Duration(hours: 6))),
          'status': 'lobby',
          'players': <String, dynamic>{},
          'matches': <String, dynamic>{},
        });
        return code;
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
      }
    }
    throw StateError('تعذّر فتح البطولة، حاول مجددًا');
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchTournament(String code) =>
      _tournament(code).snapshots();

  Future<Map<String, dynamic>?> tournamentOnce(String code) async =>
      (await _tournament(code).get()).data();

  /// A phone adds itself to the open lobby (once).
  Future<void> joinTournament(String code, Map<String, dynamic> profile) async {
    final data = (await _tournament(code).get()).data();
    if (data == null) throw StateError('البطولة غير موجودة أو انتهت');
    final players = Map<String, dynamic>.from(data['players'] as Map);
    if (players.containsKey(uid)) return;
    if (data['status'] != 'lobby') throw StateError('بدأت البطولة بالفعل');
    if (players.length >= 4) throw StateError('البطولة مكتملة');
    await _tournament(code).update({
      'players.$uid': {...profile}..remove('uid'),
    });
  }

  /// The TV writes the stage, the bracket or the champion.
  Future<void> updateTournament(String code, Map<String, Object?> fields) =>
      _tournament(code).update(fields);

  /// The emoji players can send: no text, so no chat between strangers.
  static const reactionEmoji = ['👏', '😮', '🔥', '😂', '🤝', '💪'];

  Future<void> react(String code, String emoji) => rooms
      .doc(code)
      .collection('reactions')
      .doc(uid)
      .set({'emoji': emoji, 'at': FieldValue.serverTimestamp()});

  /// Each new reaction in the room as (sender uid, emoji). Reactions sent
  /// before this screen opened are skipped.
  Stream<(String, String)> reactions(String code) {
    final seen = <String, Object?>{};
    var first = true;
    return rooms.doc(code).collection('reactions').snapshots().expand((snap) {
      final fresh = <(String, String)>[];
      for (final doc in snap.docs) {
        final at = doc.data()['at'];
        if (at == null) continue; // our own write, before the server time
        if (!first && seen[doc.id] != at) {
          fresh.add((doc.id, doc.data()['emoji'] as String? ?? ''));
        }
        seen[doc.id] = at;
      }
      first = false;
      return fresh;
    });
  }

  /// The rematch room offered in [code], if any: (new code, offered by uid).
  Stream<(String, String)?> rematchOffer(String code) =>
      rooms.doc(code).collection('rematch').doc('next').snapshots().map((snap) {
        final data = snap.data();
        if (data == null) return null;
        return (data['code'] as String, data['by'] as String);
      });

  /// Opens the next match with the same opponent: joins the room they
  /// already offered, or opens one (same visibility) and offers it.
  /// Returns the room code to play in.
  Future<String> rematch(String code, Map<String, dynamic> profile) async {
    final offer = rooms.doc(code).collection('rematch').doc('next');
    final existing = (await offer.get()).data();
    if (existing != null && existing['by'] != uid) {
      await join(existing['code'] as String, profile);
      return existing['code'] as String;
    }
    if (existing != null) return existing['code'] as String;
    final room = (await rooms.doc(code).get()).data();
    final next = await create(profile, public: room?['visibility'] == 'public');
    try {
      await offer.set({
        'code': next,
        'by': uid,
        'at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException {
      // The opponent offered one at the same moment: play theirs.
      final theirs = (await offer.get()).data();
      if (theirs == null) rethrow;
      await join(theirs['code'] as String, profile);
      return theirs['code'] as String;
    }
    return next;
  }

  Future<void> join(String code, Map<String, dynamic> profile) async {
    if (!RegExp(r'^\d{5}$').hasMatch(code)) {
      throw StateError('أدخل كود غرفة من 5 أرقام');
    }
    // On Android an error thrown inside the transaction reaches us only as
    // FirebaseException('unknown'), so the reason is carried out instead.
    String? problem;
    var mismatch = false;
    await db.runTransaction((tx) async {
      problem = null;
      mismatch = false;
      final ref = rooms.doc(code);
      final data = (await tx.get(ref)).data();
      if (data == null) {
        problem = 'الغرفة غير موجودة';
        return;
      }
      final protocol = data['protocol'];
      if (protocol != OnlineMatch.version &&
          protocol != OnlineMatch.quickVersion) {
        problem = 'نسخة اللعبة مختلفة؛ حدّث اللعبة على الجهازين';
        return;
      }
      if (data['version'] != versionFor(protocol as int)) {
        mismatch = true;
        return;
      }
      final players = (data['players'] as List)
          .map((p) => Map<String, dynamic>.from(p))
          .toList();
      if (players.any((p) => p['uid'] == uid)) return;
      if (data['status'] != 'waiting' || players.length != 1) {
        problem = 'الغرفة ممتلئة أو انتهت';
        return;
      }
      if (expiry(data).isBefore(clock.now)) {
        problem = 'انتهت صلاحية كود الغرفة';
        return;
      }
      final playersAfter = [
        ...players,
        {...profile, 'uid': uid},
      ];
      final OnlineMatch match;
      try {
        match = OnlineMatch({...data, 'players': playersAfter}, banks);
      } catch (error) {
        problem = 'تعذّر تجهيز المباراة ($error)';
        return;
      }
      tx.update(ref, {
        'players': playersAfter,
        'status': 'playing',
        'phase': 'choose',
        'updatedAt': FieldValue.serverTimestamp(),
        'startedAt': FieldValue.serverTimestamp(),
        'phaseStartedAt': FieldValue.serverTimestamp(),
        'phaseSeconds': OnlineMatch.chooseSeconds,
        'state': match.snapshot(),
      });
    });
    if (mismatch) throw BankMismatch();
    if (problem case final reason?) throw StateError(reason);
  }

  Future<void> command(
    String code,
    int revision,
    String kind, [
    int? value,
  ]) async {
    final picks = kind == 'choose' || kind == 'tiebreak';
    final seen = picks ? (await QuestionHistory.load()).seen : const <String>[];
    await db.runTransaction((tx) async {
      final ref = rooms.doc(code);
      final data = (await tx.get(ref)).data();
      if (data == null ||
          data['status'] != 'playing' ||
          data['revision'] != revision) {
        return;
      }
      final players = (data['players'] as List).cast<Map>();
      final lane = players.indexWhere((p) => p['uid'] == uid);
      if (lane < 0) throw StateError('لست مشاركًا بالغرفة');
      final automatic = ['timeout', 'next', 'forfeit'].contains(kind);
      final now = clock.now;
      final endsAt = deadline(data);
      if (automatic) {
        if (endsAt == null || now.isBefore(endsAt)) return;
      } else if (data['turnUid'] != uid) {
        throw StateError('انتظر دورك');
      } else if (endsAt != null && now.isAfter(endsAt)) {
        return;
      }
      final match = OnlineMatch(data, banks, seenBefore: seen);
      final wasLoot = match.game.lootPending;
      final event = {'kind': kind, 'value': value, 'actor': lane};
      OnlineMatch.apply(match.game, event);
      if (picks) {
        event['question'] =
            '${players[match.game.team]['age']}_${match.game.current!.id}';
      }
      final phase = OnlineMatch.phase(match.game);
      final seconds = phase == 'answer' || phase == 'loot'
          ? RaceMatch.questionSeconds
          : phase == 'result'
          ? (wasLoot && kind == 'answer' ? 6 : 3)
          : phase == 'choose'
          ? OnlineMatch.chooseSeconds
          : 0;
      tx.update(ref, {
        'events.$revision': event,
        'revision': revision + 1,
        'phase': phase,
        'turnUid': players[match.game.answeringTeam]['uid'],
        // The cannon and the elimination keep the running timer; extra time
        // restarts it (the server rules expect exactly this).
        'phaseStartedAt': ['cannon', 'eliminate'].contains(kind)
            ? data['phaseStartedAt']
            : FieldValue.serverTimestamp(),
        'phaseSeconds': seconds,
        'state': match.snapshot(),
        'status': phase == 'finished' ? 'finished' : 'playing',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // A direct write queues offline; leaving the screen never waits for its acknowledgement.
  Future<void> leave(String code) => rooms.doc(code).update({
    'status': 'closed',
    'leftBy': uid,
    'updatedAt': FieldValue.serverTimestamp(),
  });
}
