import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'castle_character.dart';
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
      if (mounted) setState(() => _data = snap.data());
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
          ),
  );
}

/// What the television shows for a room document ([data] is null until the
/// first phone has opened the room).
class TvBoard extends StatelessWidget {
  final String code, link;
  final Map<String, dynamic>? data;
  final List<List<RaceQuestion>> banks;
  const TvBoard({
    super.key,
    required this.code,
    required this.link,
    required this.data,
    required this.banks,
  });

  List<Map> get _players =>
      data == null ? const [] : (data!['players'] as List).cast<Map>();

  bool get _playing =>
      data != null && _players.length == 2 && data!['status'] != 'waiting';

  @override
  Widget build(BuildContext context) {
    final match = _playing ? OnlineMatch(data!, banks) : null;
    final game = match?.game;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Row(
        children: [
          Expanded(flex: 3, child: _slot(0, game)),
          Expanded(
            flex: 5,
            child: _playing ? _centre(game!) : _invite(),
          ),
          Expanded(flex: 3, child: _slot(1, game)),
        ],
      ),
    );
  }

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

  Widget _slot(int lane, RaceMatch? game) {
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
    final character = CastleCharacter.values[player['character'] as int].current;
    final turn = game != null && game.team == lane;
    return Container(
      key: Key('tv-slot-$lane'),
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: turn ? Colors.amber : Colors.transparent,
          width: 6,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CharacterPortrait(character: character, size: 220),
          const SizedBox(height: 12),
          Text(
            player['name'] as String,
            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          if (game != null)
            Text(
              '${game.scores[lane]}',
              key: Key('tv-score-$lane'),
              style: const TextStyle(
                fontSize: 72,
                fontWeight: FontWeight.w900,
                color: Colors.amber,
              ),
            ),
        ],
      ),
    );
  }

  Widget _centre(RaceMatch game) {
    if (data!['status'] == 'finished') {
      final a = game.scores[0], b = game.scores[1];
      final text = a == b
          ? 'تعادل!'
          : 'الفائز: ${_players[a > b ? 0 : 1]['name']}';
      return Center(
        child: Text(
          text,
          key: const Key('tv-result'),
          style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900),
          textAlign: TextAlign.center,
        ),
      );
    }
    final question = game.current;
    if (question == null) {
      return Center(
        child: Text(
          'دور ${_players[game.team]['name']} لاختيار قطعة',
          key: const Key('tv-choosing'),
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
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
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (question.flagAsset != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Image.asset(
              question.flagAsset!,
              key: const Key('tv-image'),
              height: question.flagAsset!.startsWith('assets/flags/')
                  ? 150
                  : 300,
              fit: BoxFit.contain,
            ),
          ),
        if (game.lootPending)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '🏴‍☠️ أخطأ ${_players[game.team]['name']}! هل يسرق ${_players[game.opponent]['name']} الغنيمة؟',
              key: const Key('tv-loot'),
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.bold,
                color: Colors.amber,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        if (game.cannonArmed)
          const Text(
            '💣 القذيفة مفعّلة ×2',
            style: TextStyle(fontSize: 30, color: Colors.amber),
          ),
        Text(
          question.text,
          key: const Key('tv-question'),
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        for (final i in game.currentOptionOrder)
          Builder(
            builder: (_) {
              final right = reveal && i == question.answer;
              final bad = i == wrong || (reveal && i == chosen && !right);
              final picked = i == chosen;
              final removed = i == game.eliminated;
              return Container(
                key: Key(
                  right
                      ? 'tv-option-right'
                      : bad
                      ? 'tv-option-wrong'
                      : 'tv-option',
                ),
                width: double.infinity,
                margin: const EdgeInsets.symmetric(vertical: 6),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: right
                      ? const Color(0xFF2E7D32)
                      : bad
                      ? const Color(0xFFB3261E)
                      : Colors.white12,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: picked ? Colors.amber : Colors.transparent,
                    width: 5,
                  ),
                ),
                child: Text(
                  '${question.options[i]}${picked ? '  ◀ اختار' : ''}',
                  style: TextStyle(
                    fontSize: 36,
                    color: removed ? Colors.white30 : null,
                    decoration: removed ? TextDecoration.lineThrough : null,
                  ),
                  textAlign: TextAlign.center,
                ),
              );
            },
          ),
      ],
    );
  }
}
