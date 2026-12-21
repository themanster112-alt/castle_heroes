import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'castle_board.dart';
import 'castle_character.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'online_match.dart';
import 'online_service.dart';
import 'race_game.dart';

/// The display for a television (web only): it shows a QR code, then the two
/// players and the match. It never plays: the phones are the controllers.
class TvScreen extends StatefulWidget {
  const TvScreen({super.key});
  @override
  State<TvScreen> createState() => _TvScreenState();
}

class _TvScreenState extends State<TvScreen> {
  OnlineService? _service;
  String? _code;
  Map<String, dynamic>? _data;
  StreamSubscription? _watch;
  String? _error;
  DateTime? _restartAt;
  Timer? _restart;

  /// After a match the TV waits a little on the result, then opens a fresh
  /// code by itself.
  static const _resultSeconds = 30;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final service = await OnlineService.connect();
      final code = await service.openTvSession();
      if (!mounted) return;
      setState(() {
        _service = service;
        _code = code;
      });
      _watchRoom();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذّر فتح شاشة التلفزيون');
    }
  }

  void _watchRoom() {
    _watch = _service!.watchRoom(_code!).listen((snap) {
      if (!mounted) return;
      final data = snap.data();
      final over =
          data != null &&
          (data['phase'] == 'finished' ||
              data['status'] == 'finished' ||
              data['status'] == 'closed');
      setState(() {
        _data = data;
        if (over && _restartAt == null) {
          _restartAt = DateTime.now().add(
            const Duration(seconds: _resultSeconds),
          );
          _restart = Timer(const Duration(seconds: _resultSeconds), _again);
        }
      });
    }, onError: (_) {});
  }

  Future<void> _again() async {
    await _watch?.cancel();
    try {
      final code = await _service!.openTvSession();
      if (!mounted) return;
      setState(() {
        _code = code;
        _data = null;
        _restartAt = null;
      });
      _watchRoom();
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر فتح مباراة جديدة');
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    _restart?.cancel();
    super.dispose();
  }

  /// Browsers play sound only after a key press or a tap: any press of the
  /// remote's buttons unlocks it.
  void _unlock() => unawaited(GameAudio.effect('pop', volume: .05));

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, _) {
      _unlock();
      return KeyEventResult.ignored;
    },
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _unlock,
      child: _scaffold(),
    ),
  );

  Widget _scaffold() => Scaffold(
    backgroundColor: const Color(0xFF14102B),
    body: _error != null
        ? Center(child: Text(_error!, style: const TextStyle(fontSize: 32)))
        : _code == null
        ? const Center(child: CircularProgressIndicator())
        : TvBoard(
            code: _code!,
            data: _data,
            banks: _service!.banks,
            link: '${Uri.base.origin}/?room=$_code',
            restartAt: _restartAt,
            now: _service!.clock.synchronized
                ? () => _service!.clock.now
                : null,
          ),
  );
}

/// What the television shows for a room document ([data] is null until the
/// first phone has opened the room). Everything is drawn on a fixed
/// 1600x900 canvas that is scaled to the screen, so nothing is ever cut off
/// by a browser's toolbars or a smaller window.
class TvBoard extends StatelessWidget {
  final String code, link;
  final Map<String, dynamic>? data;
  final List<List<RaceQuestion>> banks;

  /// The server's time, for the countdown (none: no countdown).
  final DateTime Function()? now;

  /// When the TV opens a fresh code by itself (shown on the result).
  final DateTime? restartAt;
  const TvBoard({
    super.key,
    required this.code,
    required this.link,
    required this.data,
    required this.banks,
    this.now,
    this.restartAt,
  });

  static const _canvas = Size(1600, 900);
  static final _soundKey = Object();

  List<Map> get _players =>
      data == null ? const [] : (data!['players'] as List).cast<Map>();

  bool get _playing =>
      data != null && _players.length == 2 && data!['status'] != 'waiting';

  bool get _over =>
      data?['phase'] == 'finished' ||
      data?['status'] == 'finished' ||
      data?['status'] == 'closed';

  @override
  Widget build(BuildContext context) {
    final game = _playing ? OnlineMatch(data!, banks).game : null;
    if (game != null) {
      // Sounds follow what changed in the match, as on the phones.
      GameAudio.react(game, key: _soundKey);
      unawaited(GameAudio.music('castle'));
      unawaited(GameAudio.quiet(game.current != null && !game.answered));
    }
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox.fromSize(
        size: _canvas,
        child: !_playing
            ? _lobby()
            : _over
            ? _Party(
                key: const Key('tv-party'),
                game: game!,
                players: _players,
                restartAt: restartAt,
              )
            : _match(game!),
      ),
    );
  }

  // ---- lobby ----------------------------------------------------------

  Widget _lobby() => Padding(
    padding: const EdgeInsets.all(32),
    child: Row(
      children: [
        Expanded(flex: 3, child: _slot(0)),
        Expanded(flex: 5, child: _invite()),
        Expanded(flex: 3, child: _slot(1)),
      ],
    ),
  );

  Widget _invite() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Text(
        'امسح الرمز بجوالك وانضم',
        key: Key('tv-invite'),
        style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 24),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: QrImageView(data: link, size: 300),
      ),
      const SizedBox(height: 16),
      Text(
        code,
        key: const Key('tv-code'),
        style: const TextStyle(
          fontSize: 64,
          fontWeight: FontWeight.w900,
          letterSpacing: 12,
        ),
      ),
    ],
  );

  Widget _slot(int lane) {
    if (lane >= _players.length) {
      return Center(
        child: Text(
          'بانتظار اللاعب ${lane + 1}…',
          key: Key('tv-slot-$lane-empty'),
          style: const TextStyle(fontSize: 32, color: Colors.white54),
        ),
      );
    }
    final player = _players[lane];
    return Container(
      key: Key('tv-slot-$lane'),
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CharacterPortrait(character: _character(player), size: 220),
          const SizedBox(height: 12),
          Text(
            player['name'] as String,
            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  static CastleCharacter _character(Map player) =>
      CastleCharacter.values[player['character'] as int].current;

  // ---- match ----------------------------------------------------------

  Widget _match(RaceMatch game) {
    final deadline = _deadline();
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 20),
      child: Column(
        children: [
          SizedBox(
            height: 180,
            child: Row(
              children: [
                Expanded(child: _strip(0, game)),
                SizedBox(
                  width: 150,
                  child: deadline == null
                      ? null
                      : _Countdown(deadline: deadline, now: now!),
                ),
                Expanded(child: _strip(1, game)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(child: _body(game)),
        ],
      ),
    );
  }

  /// When the current choice or answer runs out (none while a result shows).
  DateTime? _deadline() {
    final start = data!['phaseStartedAt'];
    final length = data!['phaseSeconds'];
    if (now == null ||
        start is! Timestamp ||
        length is! int ||
        length <= 0 ||
        !['choose', 'answer'].contains(data!['phase'])) {
      return null;
    }
    return start.toDate().add(Duration(seconds: length));
  }

  /// A player: small portrait, name, score and the helpers still in hand
  /// (lit while available, dim once used or not yet open).
  Widget _strip(int lane, RaceMatch game) {
    final player = _players[lane];
    final turn = game.answeringTeam == lane;
    final helpers = <(String, String, bool)>[
      ('💣', 'قذيفة', game.unlocked[lane] && !game.cannonUsed[lane]),
      ('🏴‍☠️', 'غنيمة', game.scores[lane] >= 50 && !game.lootUsed[lane]),
      ('❌', 'حذف', !game.eliminateUsed[lane]),
      ('⏱', 'وقت', !game.extendUsed[lane]),
    ];
    return Container(
      key: Key('tv-slot-$lane'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: turn ? Colors.amber : Colors.transparent,
          width: 5,
        ),
      ),
      child: Row(
        children: [
          CharacterPortrait(character: _character(player), size: 110),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player['name'] as String,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (emoji, label, ready) in helpers)
                      Opacity(
                        opacity: ready ? 1 : .28,
                        child: Container(
                          key: Key(
                            'tv-helper-$lane-$label-${ready ? 'on' : 'off'}',
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: ready
                                ? const Color(0xFF3B2F7F)
                                : Colors.white12,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: ready ? Colors.amber : Colors.white24,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            '$emoji $label',
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          AnimatedSwitcher(
            key: Key('tv-score-$lane'),
            duration: const Duration(milliseconds: 600),
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: CurvedAnimation(
                parent: animation,
                curve: Curves.elasticOut,
              ),
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Text(
              '${game.scores[lane]}',
              key: ValueKey(game.scores[lane]),
              style: const TextStyle(
                fontSize: 68,
                fontWeight: FontWeight.w900,
                color: Colors.amber,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(String text, Key key) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      key: key,
      style: const TextStyle(
        fontSize: 40,
        fontWeight: FontWeight.bold,
        color: Colors.amber,
      ),
      textAlign: TextAlign.center,
    ),
  );

  Widget _body(RaceMatch game) {
    final question = game.current;
    if (question == null) {
      final names = [for (final p in _players) p['name'] as String];
      final left =
          game.stoneTotal * 2 -
          game.usedStones[0].length -
          game.usedStones[1].length;
      return Row(
        children: [
          Expanded(
            child: Center(
              child: Text(
                'دور ${names[game.team]}\nلاختيار قطعة${game.cannonArmed ? '\n\n💣 القذيفة مفعّلة ×2' : ''}',
                key: const Key('tv-choosing'),
                style: const TextStyle(
                  fontSize: 52,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          AspectRatio(
            aspectRatio: CastleArt.aspectRatio,
            child: CastleBoard(
              game: game,
              names: names,
              characters: [for (final p in _players) _character(p)],
              enabled: false,
              onStone: (_) {},
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                'بقي $left قطعة',
                key: const Key('tv-pieces-left'),
                style: const TextStyle(fontSize: 40, color: Colors.white70),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      );
    }
    // What was answered last: the ledger's final event while the answer is
    // still on screen. A timeout has no choice to show.
    final events = Map<String, dynamic>.from(data!['events'] as Map);
    final last = events.isEmpty
        ? null
        : Map<String, dynamic>.from(events['${events.length - 1}'] as Map);
    final chosen = last?['kind'] == 'answer' ? last!['value'] as int? : null;
    final reveal = game.answered;
    final wrong = game.wrongOption;
    final image = question.flagAsset;
    final options = [
      for (final i in game.currentOptionOrder)
        if (i != game.eliminated || game.lootPending)
          _option(
            question.options[i],
            right: reveal && i == question.answer,
            bad: i == wrong || (reveal && i == chosen && i != question.answer),
            picked: i == chosen,
            removed: false,
            wide: image != null,
          ),
    ];
    final text = Text(
      question.text,
      key: const Key('tv-question'),
      style: const TextStyle(fontSize: 46, fontWeight: FontWeight.bold),
      textAlign: TextAlign.center,
    );
    return Column(
      children: [
        if (game.lootPending)
          _banner(
            '🏴‍☠️ أخطأ ${_players[game.team]['name']}! هل يسرق ${_players[game.opponent]['name']} الغنيمة؟',
            const Key('tv-loot'),
          )
        else if (game.cannonArmed)
          _banner('💣 القذيفة مفعّلة ×2', const Key('tv-cannon')),
        Expanded(
          child: image != null
              ? Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 24),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            image,
                            key: const Key('tv-image'),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 7,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          text,
                          const SizedBox(height: 14),
                          ...options,
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    text,
                    const SizedBox(height: 28),
                    Wrap(
                      spacing: 20,
                      runSpacing: 20,
                      alignment: WrapAlignment.center,
                      children: options,
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _option(
    String label, {
    required bool right,
    required bool bad,
    required bool picked,
    required bool removed,
    required bool wide,
  }) => AnimatedScale(
    scale: right ? 1.04 : 1,
    duration: const Duration(milliseconds: 400),
    curve: Curves.elasticOut,
    child: Container(
      key: Key(
        right
            ? 'tv-option-right'
            : bad
            ? 'tv-option-wrong'
            : 'tv-option',
      ),
      width: wide ? double.infinity : 720,
      height: wide ? 96 : 150,
      margin: EdgeInsets.symmetric(vertical: wide ? 5 : 0),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: right
            ? const Color(0xFF2E7D32)
            : bad
            ? const Color(0xFFB3261E)
            : Colors.white12,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: picked ? Colors.amber : Colors.transparent,
          width: 6,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 38,
            color: removed ? Colors.white30 : null,
            decoration: removed ? TextDecoration.lineThrough : null,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

/// Seconds left; only this small widget redraws while time runs.
class _Countdown extends StatefulWidget {
  final DateTime deadline;
  final DateTime Function() now;
  const _Countdown({required this.deadline, required this.now});
  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.deadline.difference(widget.now());
    final seconds = left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
    return Center(
      child: Text(
        '$seconds',
        key: const Key('tv-seconds'),
        style: TextStyle(
          fontSize: 72,
          fontWeight: FontWeight.w900,
          color: seconds <= 5 ? const Color(0xFFFF6B5E) : Colors.white,
        ),
      ),
    );
  }
}

/// "A new match opens in N seconds" on the result screen.
class _Again extends StatefulWidget {
  final DateTime until;
  const _Again({required this.until});
  @override
  State<_Again> createState() => _AgainState();
}

class _AgainState extends State<_Again> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until.difference(DateTime.now()).inSeconds.clamp(0, 99);
    return Text(
      'مباراة جديدة (رمز جديد) بعد $left ثانية',
      key: const Key('tv-again'),
      style: const TextStyle(fontSize: 28, color: Colors.white60),
    );
  }
}

/// The end of the match: the winner with falling paper, or a draw.
class _Party extends StatefulWidget {
  final RaceMatch game;
  final List<Map> players;
  final DateTime? restartAt;
  const _Party({
    super.key,
    required this.game,
    required this.players,
    this.restartAt,
  });
  @override
  State<_Party> createState() => _PartyState();
}

class _PartyState extends State<_Party> {
  Timer? _again;
  int _round = 0;

  @override
  void initState() {
    super.initState();
    // The paper keeps coming while the TV stays on the result.
    _again = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() => _round++);
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  /// Per player: right answers, wrong ones, the longest streak and steals.
  Widget _stats() {
    final game = widget.game;
    Widget cell(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Text(text, style: const TextStyle(fontSize: 28)),
    );
    return Container(
      key: const Key('tv-stats'),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (var i = 0; i < 2; i++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 170,
                  child: Text(
                    widget.players[i]['name'] as String,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                cell('✅ ${game.correctAnswers[i]}'),
                cell('❌ ${game.wrongAnswers[i] + game.timedOutAnswers[i]}'),
                cell('🔥 سلسلة ${game.bestStreak[i]}'),
                cell('🏴‍☠️ ${game.steals[i]}'),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final winner = game.resultWinner;
    final scores = [
      for (var i = 0; i < 2; i++)
        Column(
          children: [
            Text(
              widget.players[i]['name'] as String,
              style: TextStyle(
                fontSize: 40,
                fontWeight: i == winner ? FontWeight.w900 : FontWeight.normal,
              ),
            ),
            Text(
              '${game.scores[i]}',
              key: Key('tv-score-$i'),
              style: TextStyle(
                fontSize: 84,
                fontWeight: FontWeight.w900,
                color: i == winner ? Colors.amber : Colors.white70,
              ),
            ),
          ],
        ),
    ];
    final title = winner != null
        ? '🏆 الفائز: ${widget.players[winner]['name']} 🏆'
        : game.scores[0] == game.scores[1] && !game.incomplete
        ? 'تعادل! 🤝'
        : 'انتهت المباراة';
    return Stack(
      alignment: Alignment.center,
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title,
              key: const Key('tv-result'),
              style: const TextStyle(
                fontSize: 72,
                fontWeight: FontWeight.w900,
                color: Colors.amber,
              ),
            ),
            const SizedBox(height: 16),
            if (winner != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: .6, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.elasticOut,
                builder: (_, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: CharacterPortrait(
                  character: TvBoard._character(widget.players[winner]),
                  size: 340,
                ),
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [scores[0], const SizedBox(width: 120), scores[1]],
            ),
            const SizedBox(height: 20),
            _stats(),
            if (widget.restartAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _Again(until: widget.restartAt!),
              ),
          ],
        ),
        if (winner != null) ...[
          Positioned(
            bottom: 0,
            left: 200,
            child: Confetti(
              key: ValueKey('a$_round'),
              size: const Size(500, 600),
            ),
          ),
          Positioned(
            bottom: 0,
            right: 200,
            child: Confetti(
              key: ValueKey('b$_round'),
              size: const Size(500, 600),
            ),
          ),
        ],
      ],
    );
  }
}
