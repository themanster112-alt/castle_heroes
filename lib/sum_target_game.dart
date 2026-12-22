import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart' show WarriorAge, raceGold;
import 'sum_target.dart';

/// "جمع الهدف": a target number and tiles; press the tiles that add up to
/// it. Three rounds; the time taken sets the stars (a sum that goes past the
/// target is a mistake that costs three seconds).
class SumTargetScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass a fixed order.
  final Random? random;
  const SumTargetScreen({super.key, required this.stage, this.random});

  static const rounds = 3;

  /// Seconds for three stars and for two; slower than that is one star.
  static (int, int) limits(WarriorAge age, int cycle) {
    final c = min(cycle, 8);
    if (age == WarriorAge.child) return c < 4 ? (30, 50) : (40, 65);
    return c < 2
        ? (30, 50)
        : c < 4
        ? (40, 65)
        : (50, 80);
  }

  @override
  State<SumTargetScreen> createState() => _SumTargetScreenState();
}

class _SumTargetScreenState extends State<SumTargetScreen> {
  late final Random _random = widget.random ?? widget.stage.random;
  late final (int, int) _limits = SumTargetScreen.limits(
    widget.stage.age,
    widget.stage.cycle,
  );
  late SumRound _round = _next();
  final Set<int> _picked = {};
  final Set<int> _gone = {};
  int _roundNo = 1, _mistakes = 0, _hints = 0, _secs = 0, _stars = 0;
  int? _hinted;
  bool _busy = false, _done = false, _reveal = false, _paused = false;
  Timer? _timer;

  @visibleForTesting
  SumRound get roundForTest => _round;
  @visibleForTesting
  int get mistakesForTest => _mistakes;
  @visibleForTesting
  int get roundNoForTest => _roundNo;

  SumRound _next() => SumRound.generate(
    child: widget.stage.age == WarriorAge.child,
    cycle: widget.stage.cycle,
    random: _random,
  );

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _done || _paused) return;
      setState(() => _secs++);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _paused = true;
      await GameIntro.show(context, StageKind.sumTarget);
      _paused = false;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tap(int i) {
    if (_busy || _done || _gone.contains(i)) return;
    unawaited(GameAudio.effect('card_flip'));
    setState(() {
      _hinted = null;
      if (!_picked.add(i)) _picked.remove(i);
    });
    final sum = _round.sumOf(_picked);
    if (sum == _round.target) {
      _busy = true;
      unawaited(GameAudio.effect('match'));
      setState(() => _gone.addAll(_picked));
      Timer(const Duration(milliseconds: 650), () {
        if (!mounted) return;
        if (_roundNo >= SumTargetScreen.rounds) {
          _finish();
          return;
        }
        setState(() {
          _roundNo++;
          _round = _next();
          _picked.clear();
          _gone.clear();
          _busy = false;
        });
      });
    } else if (sum > _round.target) {
      _busy = true;
      _mistakes++;
      _secs += 3;
      unawaited(GameAudio.effect('wrong', volume: .5));
      Timer(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        setState(() {
          _picked.clear();
          _busy = false;
        });
      });
    }
  }

  /// A hint lights one tile of a way to the target (one that holds what is
  /// already chosen, if there is one). It takes a star, unless an ad is
  /// watched (or the paid version is owned).
  Future<void> _hint() async {
    if (_busy || _done) return;
    _paused = true;
    final free = await HelperChoice.ask(context, 'ينقص نجمة');
    _paused = false;
    if (free == null || !mounted || _done || _busy) return;
    if (!free) _hints++;
    var way = _round.waysFrom(_picked);
    if (way == null) {
      _picked.clear();
      way = _round.solution;
    }
    final left = [
      for (final i in way)
        if (!_picked.contains(i)) i,
    ];
    setState(() => _hinted = left.isEmpty ? null : left.first);
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    final byTime = _secs <= _limits.$1
        ? 3
        : _secs <= _limits.$2
        ? 2
        : 1;
    _stars = max(1, byTime - _hints);
    unawaited(GameAudio.effect('win'));
    unawaited(JourneyProgress.record(widget.stage, _stars));
    Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _reveal = true);
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0E1A2B),
    extendBodyBehindAppBar: true,
    appBar: floatingBar(
      title: Text('🎯 المرحلة ${widget.stage.number}: جمع الهدف'),
      actions: [
        IconButton(
          key: const ValueKey('sum-help'),
          tooltip: 'كيف ألعب؟',
          onPressed: () =>
              GameIntro.show(context, StageKind.sumTarget, force: true),
          icon: const Icon(Icons.help_outline),
        ),
      ],
    ),
    body: StageBackdrop(
      image: 'assets/backgrounds/stage_true_false.jpg',
      shade: .3,
      child: SafeArea(child: _reveal ? _result() : _play()),
    ),
  );

  Widget _result() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: StageResultCard(
        stage: widget.stage,
        stars: _stars,
        hint:
            'أنهيتها خلال $_secs ثانية'
            '${_mistakes > 0 ? ' مع $_mistakes أخطاء (كل خطأ يضيف 3 ثوانٍ)' : ''}.'
            '${_stars == 3 ? ' حساب حارس حقيقي! 🎯' : ' بوقت أقل تأخذ نجومًا أكثر.'}',
        onNext: () => Navigator.pop(context, 'next'),
        onMap: () => Navigator.pop(context),
        onRetry: () => Navigator.pop(context, 'retry'),
      ),
    ),
  );

  Widget _play() {
    final sum = _round.sumOf(_picked);
    final columns = _round.tiles.length <= 6 ? 3 : 4;
    return Column(
      children: [
        const SizedBox(height: 8),
        Text(
          'الجولة $_roundNo/${SumTargetScreen.rounds} • الوقت: $_secs ثانية • الأخطاء: $_mistakes',
          key: const ValueKey('sum-status'),
          style: TextStyle(
            color: _secs > _limits.$2
                ? Colors.redAccent
                : _secs > _limits.$1
                ? Colors.orangeAccent
                : raceGold,
            fontSize: 16,
            shadows: const [Shadow(blurRadius: 8)],
          ),
        ),
        Text(
          'ثلاث نجوم حتى ${_limits.$1} ثانية، نجمتان حتى ${_limits.$2}',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Text(
          'الهدف',
          style: const TextStyle(color: Colors.white70, fontSize: 16),
        ),
        Text(
          '${_round.target}',
          key: const ValueKey('sum-target'),
          style: const TextStyle(
            color: raceGold,
            fontSize: 64,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(blurRadius: 12)],
          ),
        ),
        Text(
          'مجموعك: $sum',
          key: const ValueKey('sum-now'),
          style: TextStyle(
            color: sum > _round.target ? Colors.redAccent : Colors.white,
            fontSize: 22,
          ),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < _round.tiles.length; i++)
                    SizedBox(
                      width: min(
                        92,
                        (MediaQuery.sizeOf(context).width -
                                40 -
                                12 * (columns - 1)) /
                            columns,
                      ),
                      height: 76,
                      child: _tile(i),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
            key: const ValueKey('sum-hint'),
            onPressed: _done ? null : _hint,
            style: OutlinedButton.styleFrom(
              foregroundColor: raceGold,
              side: const BorderSide(color: raceGold),
              backgroundColor: const Color(0x9910192E),
            ),
            icon: const Text('💡'),
            label: const Text('تلميح (−⭐)'),
          ),
        ),
      ],
    );
  }

  Widget _tile(int i) {
    final gone = _gone.contains(i);
    final picked = _picked.contains(i);
    final wrong =
        _busy && picked && !gone && _round.sumOf(_picked) > _round.target;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: gone ? 0 : 1,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 250),
        scale: gone
            ? .4
            : picked
            ? 1.08
            : 1,
        child: GestureDetector(
          key: ValueKey('sum-tile-$i'),
          onTap: () => _tap(i),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: wrong
                  ? const Color(0xFF8A1E1E)
                  : picked
                  ? const Color(0xFF2E7D32)
                  : const Color(0xFF1B2A4A),
              border: Border.all(
                color: _hinted == i ? Colors.amberAccent : raceGold,
                width: _hinted == i ? 4 : 2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 6,
                  offset: Offset(1, 3),
                ),
              ],
            ),
            child: Center(
              child: Text(
                '${_round.tiles[i]}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
