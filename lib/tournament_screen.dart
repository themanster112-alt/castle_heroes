import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'online_screen.dart' show OnlineRoomScreen;
import 'online_service.dart';
import 'tournament.dart';

/// The phone of a tournament player (web only). It shows the bracket, keeps
/// the screen awake, and enters the room of its match by itself when the TV
/// opens it. A player who lost can keep watching or just leave: nothing in
/// the other matches depends on them.
class TournamentLobbyScreen extends StatefulWidget {
  final OnlineService service;
  final String code;
  const TournamentLobbyScreen({
    super.key,
    required this.service,
    required this.code,
  });
  @override
  State<TournamentLobbyScreen> createState() => _TournamentLobbyScreenState();
}

class _TournamentLobbyScreenState extends State<TournamentLobbyScreen> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream = widget
      .service
      .watchTournament(widget.code);
  final _entered = <String>{};
  bool _entering = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      try {
        unawaited(WakelockPlus.enable());
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
    }
    super.dispose();
  }

  /// My match, when the TV has opened its room and it has no winner yet.
  String? _roomToEnter(Map<String, dynamic> matches) {
    final uid = widget.service.uid;
    for (final id in Bracket.order) {
      final match = matches[id] as Map?;
      if (match == null || match['winner'] != null) continue;
      if (match['a'] != uid && match['b'] != uid) continue;
      final code = match['code'] as String?;
      if (code != null && !_entered.contains(code)) return code;
    }
    return null;
  }

  Future<void> _enter(String code, Map<String, dynamic> profile) async {
    if (_entering) return;
    _entering = true;
    _entered.add(code);
    try {
      var service = widget.service;
      try {
        await service.tvEnter(code, profile, quick: true);
      } on BankMismatch {
        service = await OnlineService.connect(fresh: true);
        await service.tvEnter(code, profile, quick: true);
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              OnlineRoomScreen(service: service, code: code, tournament: true),
        ),
      );
    } catch (_) {
      // The room is gone or taken (a walkover decided it): stay in the lobby.
    } finally {
      _entering = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('🏆 بطولة القلعة')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        if (data == null) {
          return Center(
            child: snapshot.connectionState == ConnectionState.waiting
                ? const CircularProgressIndicator()
                : const Text('البطولة غير موجودة أو انتهت'),
          );
        }
        final uid = widget.service.uid;
        final players = Map<String, dynamic>.from(data['players'] as Map);
        final matches = Map<String, dynamic>.from(
          (data['matches'] as Map?) ?? const {},
        );
        final status = data['status'] as String? ?? 'lobby';
        final mine = players[uid] as Map?;
        final room = mine == null ? null : _roomToEnter(matches);
        if (room != null && !_entering) {
          final profile = Map<String, dynamic>.from(mine!);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_enter(room, profile));
          });
        }
        return _body(
          status: status,
          players: players,
          matches: matches,
          champion: data['champion'] as String?,
          uid: uid,
        );
      },
    ),
  );

  Widget _body({
    required String status,
    required Map<String, dynamic> players,
    required Map<String, dynamic> matches,
    required String? champion,
    required String uid,
  }) {
    final current = Bracket.current(matches);
    final inMatch =
        current != null &&
        ((matches[current] as Map)['a'] == uid ||
            (matches[current] as Map)['b'] == uid);
    final String line;
    if (!players.containsKey(uid)) {
      line = 'لست ضمن لاعبي هذه البطولة';
    } else if (status == 'lobby') {
      line = 'انتظر بدء البطولة… (${players.length}/${Bracket.maxPlayers})';
    } else if (status == 'done') {
      line = champion == uid
          ? '🏆 أنت بطل البطولة!'
          : 'انتهت البطولة. شكرًا للعب!';
    } else if (inMatch) {
      line = 'دورك الآن! جارٍ فتح غرفتك…';
    } else if (_eliminated(matches, uid)) {
      line = 'خرجت من البطولة. تابع المباريات على التلفزيون 📺';
    } else {
      line = 'انتظر دورك وتابع التلفزيون 📺';
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              line,
              key: const Key('tournament-line'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            if (status == 'lobby')
              Wrap(
                spacing: 8,
                children: [
                  for (final p in players.values)
                    Chip(label: Text((p as Map)['name'] as String)),
                ],
              )
            else
              FittedBox(
                child: BracketView(
                  players: players,
                  matches: matches,
                  playingNow: current,
                  me: uid,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static bool _eliminated(Map<String, dynamic> matches, String uid) {
    for (final id in Bracket.order) {
      final match = matches[id] as Map?;
      if (match == null || match['winner'] == null) continue;
      if ((match['a'] == uid || match['b'] == uid) && match['winner'] != uid) {
        return true;
      }
    }
    return false;
  }
}
