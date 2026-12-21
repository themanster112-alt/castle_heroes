import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'castle_character.dart';
import 'motion.dart';
import 'online_match.dart';
import 'online_service.dart';
import 'tournament.dart';
import 'tv_screen.dart';

/// The television runs a four-player knockout: it draws the pairs, opens a
/// room for each match, shows the match, and moves the winners on. The
/// phones are the players (see tournament_screen.dart).
class TvTournamentScreen extends StatefulWidget {
  /// A tournament opened before (the page was reloaded): continue it.
  final String? resumeCode;
  const TvTournamentScreen({super.key, this.resumeCode});
  @override
  State<TvTournamentScreen> createState() => _TvTournamentScreenState();
}

class _TvTournamentScreenState extends State<TvTournamentScreen> {
  static const noShowSeconds = 60;
  static const introSeconds = 6, resultSeconds = 8, championSeconds = 45;

  OnlineService? _service;
  String? _code, _error;
  Map<String, dynamic>? _doc, _room;
  StreamSubscription? _docSub, _roomSub;
  String? _watchedRoom, _matchId, _pendingWinner, _note;
  String _stage = 'lobby'; // lobby intro waiting playing result champion
  DateTime? _openedAt;
  Timer? _tick, _later;
  bool _drawing = false, _opening = false;
  final _random = Random();

  @override
  void initState() {
    super.initState();
    try {
      unawaited(WakelockPlus.enable());
    } catch (_) {}
    _start();
  }

  Future<void> _start() async {
    try {
      final service = await OnlineService.connect();
      final code = widget.resumeCode ?? await service.openTournament();
      if (!mounted) return;
      setState(() {
        _service = service;
        _code = code;
      });
      _docSub = service.watchTournament(code).listen(_onDoc, onError: (_) {});
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر فتح البطولة');
    }
  }

  @override
  void dispose() {
    _docSub?.cancel();
    _roomSub?.cancel();
    _tick?.cancel();
    _later?.cancel();
    try {
      unawaited(WakelockPlus.disable());
    } catch (_) {}
    super.dispose();
  }

  Map<String, dynamic> get _players =>
      Map<String, dynamic>.from((_doc?['players'] as Map?) ?? const {});
  Map<String, dynamic> get _matches =>
      Map<String, dynamic>.from((_doc?['matches'] as Map?) ?? const {});

  void _after(int seconds, VoidCallback action) {
    _later?.cancel();
    _later = Timer(Duration(seconds: seconds), () {
      if (mounted) action();
    });
  }

  // ---- the tournament document ------------------------------------------

  void _onDoc(DocumentSnapshot<Map<String, dynamic>> snap) {
    final data = snap.data();
    if (data == null || !mounted) return;
    setState(() => _doc = data);
    final status = data['status'];
    if (status == 'lobby') {
      // Full (six): the draw follows by itself; otherwise the host starts it.
      if (_players.length == Bracket.maxPlayers && !_drawing) {
        _drawing = true;
        _after(4, _draw);
      }
    } else if (status == 'running') {
      _drive();
    } else if (status == 'done' && _stage != 'champion') {
      _roomSub?.cancel();
      setState(() => _stage = 'champion');
      _after(championSeconds, _again);
    }
  }

  /// The host's button: starts with the players who joined (three or more).
  void _startNow() {
    if (_drawing || _players.length < Bracket.minPlayers) return;
    setState(() => _drawing = true);
    unawaited(_draw());
  }

  Future<void> _draw() async {
    final matches = Bracket.draw(_players.keys.toList(), _random);
    await _service!.updateTournament(_code!, {
      'matches': matches,
      'status': 'running',
    });
  }

  /// Decides what the TV shows from the document: the match to play now.
  void _drive() {
    final matches = _matches;
    final id = Bracket.current(matches);
    if (id == null) {
      final champion = Bracket.champion(matches);
      if (champion != null && _doc?['status'] != 'done') {
        unawaited(
          _service!.updateTournament(_code!, {
            'status': 'done',
            'champion': champion,
          }),
        );
      }
      return;
    }
    if (id == _matchId) return;
    _matchId = id;
    _pendingWinner = null;
    _note = null;
    _room = null;
    _roomSub?.cancel();
    _watchedRoom = null;
    final match = Map<String, dynamic>.from(matches[id] as Map);
    final code = match['code'] as String?;
    if (code != null) {
      // Resumed after a reload: the room is already open.
      _openedAt = DateTime.fromMillisecondsSinceEpoch(
        (match['openedAt'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      );
      _watchRoom(code);
      setState(() => _stage = 'waiting');
    } else {
      setState(() => _stage = 'intro');
      _after(introSeconds, () => _openMatch(id));
    }
  }

  Future<void> _openMatch(String id) async {
    if (_opening || _matchId != id) return;
    _opening = true;
    try {
      final code = await _service!.openTvSession();
      final now = DateTime.now();
      await _service!.updateTournament(_code!, {
        'matches.$id.code': code,
        'matches.$id.openedAt': now.millisecondsSinceEpoch,
      });
      _openedAt = now;
      _watchRoom(code);
      if (mounted) setState(() => _stage = 'waiting');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر فتح المباراة');
    } finally {
      _opening = false;
    }
  }

  // ---- the match room -----------------------------------------------------

  void _watchRoom(String code) {
    if (_watchedRoom == code) return;
    _watchedRoom = code;
    _roomSub?.cancel();
    _roomSub = _service!.watchRoom(code).listen((snap) {
      if (!mounted) return;
      final data = snap.data();
      setState(() => _room = data);
      if (data == null) return;
      final players = (data['players'] as List).cast<Map>();
      final over =
          data['phase'] == 'finished' ||
          data['status'] == 'finished' ||
          data['status'] == 'closed';
      if (over && _pendingWinner == null && players.length == 2) {
        _finishFromRoom(data, players);
      } else if (!over && players.length == 2 && _stage == 'waiting') {
        setState(() => _stage = 'playing');
      }
    }, onError: (_) {});
  }

  void _finishFromRoom(Map<String, dynamic> data, List<Map> players) {
    final id = _matchId;
    if (id == null) return;
    final match = _matches[id] as Map;
    int? resultWinner;
    var scores = [0, 0];
    try {
      final game = OnlineMatch(data, _service!.banks).game;
      resultWinner = game.resultWinner;
      scores = List.of(game.scores);
    } catch (_) {}
    final lane = Bracket.winnerLane(resultWinner, scores);
    final uid = players[lane]['uid'] as String;
    if (uid != match['a'] && uid != match['b']) return; // not our players
    _pendingWinner = uid;
    setState(() => _stage = 'result');
    _after(resultSeconds, _commitWinner);
  }

  /// 60 seconds after the room opened: who came?
  Future<void> _onTick() async {
    if (!mounted) return;
    if (_stage == 'waiting' && _openedAt != null && _pendingWinner == null) {
      final left =
          noShowSeconds - DateTime.now().difference(_openedAt!).inSeconds;
      if (left <= 0 && !_opening) {
        _opening = true;
        try {
          await _noShow();
        } finally {
          _opening = false;
        }
      } else {
        setState(() {});
      }
    }
  }

  Future<void> _noShow() async {
    final id = _matchId;
    if (id == null) return;
    final match = _matches[id] as Map;
    final room = (await _service!.rooms.doc(match['code'] as String).get())
        .data();
    final players = room == null
        ? const <Map>[]
        : (room['players'] as List).cast<Map>();
    if (players.length >= 2) return; // both came: the match goes on
    final String winner;
    if (players.length == 1 &&
        [match['a'], match['b']].contains(players[0]['uid'])) {
      winner = players[0]['uid'] as String;
      _note = 'الآخر لم يدخل: فاز ${_name(winner)} بالانسحاب';
    } else {
      winner = match['a'] as String;
      _note = 'لم يدخل أحد: تقدّم ${_name(winner)}';
    }
    _pendingWinner = winner;
    if (mounted) setState(() => _stage = 'result');
    _after(resultSeconds, _commitWinner);
  }

  String _name(String uid) =>
      ((_players[uid] as Map?)?['name'] as String?) ?? '؟';

  Future<void> _commitWinner() async {
    final id = _matchId, winner = _pendingWinner;
    if (id == null || winner == null) return;
    final merged = {
      ..._matches,
      id: {...(_matches[id] as Map), 'winner': winner},
    };
    final next = Bracket.advance(merged);
    final fields = <String, Object?>{'matches.$id.winner': winner};
    for (final other in Bracket.order) {
      if (other != id &&
          next[other] != null &&
          jsonEncode(next[other]) != jsonEncode(merged[other])) {
        fields['matches.$other'] = next[other];
      }
    }
    if (id == 'final') {
      fields['status'] = 'done';
      fields['champion'] = winner;
    }
    _matchId = null;
    _pendingWinner = null;
    await _service!.updateTournament(_code!, fields);
  }

  void _again() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const TvTournamentScreen()),
    );
  }

  // ---- the screens ----------------------------------------------------------

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF14102B),
    body: _error != null
        ? Center(child: Text(_error!, style: const TextStyle(fontSize: 32)))
        : _code == null || _doc == null
        ? const Center(child: CircularProgressIndicator())
        : FittedBox(
            fit: BoxFit.contain,
            child: SizedBox.fromSize(
              size: const Size(1600, 900),
              child: _view(),
            ),
          ),
  );

  Widget _view() => switch (_stage) {
    'lobby' => _lobby(),
    'champion' => _champion(),
    'playing' => _match(),
    'result' when _note == null && _room != null => _match(),
    _ => _bracketScreen(),
  };

  Widget _match() => Stack(
    children: [
      // Without its own scaling: the board draws on the same canvas.
      TvBoard(
        key: ValueKey(_watchedRoom),
        code: _code!,
        link: '',
        data: _room,
        banks: _service!.banks,
        now: _service!.clock.synchronized ? () => _service!.clock.now : null,
      ),
      Positioned(
        top: 4,
        left: 0,
        right: 0,
        child: Center(
          child: Text(
            Bracket.title(_matchId ?? 'final'),
            style: const TextStyle(fontSize: 22, color: Colors.white54),
          ),
        ),
      ),
    ],
  );

  Widget _lobby() {
    final players = _players;
    final entries = players.entries.toList();
    return Padding(
      padding: const EdgeInsets.all(40),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  '🏆 بطولة القلعة',
                  style: TextStyle(fontSize: 56, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                const Text(
                  'امسح الرمز بجوالك وانضم (3 إلى 6 لاعبين)',
                  key: Key('tv-tournament-invite'),
                  style: TextStyle(fontSize: 32),
                ),
                const SizedBox(height: 20),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(
                    data: '${Uri.base.origin}/?t=$_code',
                    size: 320,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _code!,
                  key: const Key('tv-tournament-code'),
                  style: const TextStyle(
                    fontSize: 60,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 10,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < Bracket.maxPlayers; i++)
                  Container(
                    key: Key(
                      i < entries.length
                          ? 'tv-player-$i'
                          : 'tv-player-$i-empty',
                    ),
                    height: 92,
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: i < entries.length
                        ? Row(
                            children: [
                              CharacterPortrait(
                                character: CastleCharacter
                                    .values[(entries[i].value
                                            as Map)['character']
                                        as int]
                                    .current,
                                size: 70,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(
                                  (entries[i].value as Map)['name'] as String,
                                  style: const TextStyle(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          )
                        : const Center(
                            child: Text(
                              'بانتظار لاعب…',
                              style: TextStyle(
                                fontSize: 32,
                                color: Colors.white38,
                              ),
                            ),
                          ),
                  ),
                if (_drawing)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'القرعة بعد لحظات…',
                      key: Key('tv-drawing'),
                      style: TextStyle(fontSize: 34, color: Colors.amber),
                    ),
                  )
                else if (players.length >= Bracket.minPlayers)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: FilledButton(
                      key: const Key('tv-start'),
                      autofocus: true,
                      onPressed: _startNow,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 40,
                          vertical: 16,
                        ),
                      ),
                      child: Text(
                        'ابدأ البطولة (${players.length} لاعبين)',
                        style: const TextStyle(fontSize: 34),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The bracket with what happens next (intro, waiting for the two phones,
  /// or the walkover note).
  Widget _bracketScreen() {
    final id = _matchId;
    final match = id == null ? null : _matches[id] as Map?;
    String line;
    if (_note != null) {
      line = _note!;
    } else if (match == null) {
      line = '';
    } else {
      final names =
          '${_name(match['a'] as String)} ضد ${_name(match['b'] as String)}';
      line = _stage == 'intro'
          ? 'التالي: $names'
          : '$names\nادخلا من جوالكما — $_secondsLeft ثانية';
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        BracketView(
          players: _players,
          matches: _matches,
          playingNow: id,
          scale: 1.5,
        ),
        const SizedBox(height: 40),
        Text(
          line,
          key: const Key('tv-bracket-line'),
          style: const TextStyle(
            fontSize: 46,
            fontWeight: FontWeight.bold,
            color: Colors.amber,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  int get _secondsLeft => _openedAt == null
      ? noShowSeconds
      : max(0, noShowSeconds - DateTime.now().difference(_openedAt!).inSeconds);

  Widget _champion() {
    final uid = _doc?['champion'] as String?;
    final profile = uid == null ? null : _players[uid] as Map?;
    return Stack(
      alignment: Alignment.center,
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              '🏆 بطل البطولة 🏆',
              key: Key('tv-champion'),
              style: TextStyle(
                fontSize: 80,
                fontWeight: FontWeight.w900,
                color: Colors.amber,
              ),
            ),
            if (profile != null) ...[
              const SizedBox(height: 10),
              CharacterPortrait(
                character:
                    CastleCharacter.values[profile['character'] as int].current,
                size: 360,
              ),
              Text(
                profile['name'] as String,
                style: const TextStyle(
                  fontSize: 70,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'بطولة جديدة بعد قليل…',
              style: TextStyle(fontSize: 28, color: Colors.white54),
            ),
          ],
        ),
        Positioned(
          bottom: 0,
          left: 150,
          child: const Confetti(size: Size(500, 650)),
        ),
        Positioned(
          bottom: 0,
          right: 150,
          child: const Confetti(size: Size(500, 650)),
        ),
      ],
    );
  }
}

/// What the television opens with: a single match, or a tournament.
class TvMenu extends StatelessWidget {
  const TvMenu({super.key});

  @override
  Widget build(BuildContext context) {
    Widget button(
      Key key,
      String label,
      Widget Function() screen,
      bool first,
    ) => SizedBox(
      width: 520,
      height: 160,
      child: FilledButton(
        key: key,
        autofocus: first,
        style: FilledButton.styleFrom(
          textStyle: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900),
        ),
        onPressed: () => Navigator.of(context)
            .pushReplacement(MaterialPageRoute<void>(builder: (_) => screen())),
        child: Text(label),
      ),
    );
    return Scaffold(
      backgroundColor: const Color(0xFF14102B),
      body: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox.fromSize(
          size: const Size(1600, 900),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                '🏰 أبطال القلعة على التلفزيون',
                style: TextStyle(fontSize: 60, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 60),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  button(
                    const Key('tv-menu-match'),
                    '⚔️ مباراة',
                    () => const TvScreen(),
                    true,
                  ),
                  const SizedBox(width: 60),
                  button(
                    const Key('tv-menu-tournament'),
                    '🏆 بطولة',
                    () => const TvTournamentScreen(),
                    false,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
