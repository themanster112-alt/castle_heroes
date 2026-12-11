import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'game_intro.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart';
import 'stage_questions.dart';

/// "صح ولا خطأ": a question with one proposed answer; the player says right
/// or wrong, ten times, against one clock for the whole round.
class TrueFalseScreen extends StatefulWidget {
  final JourneyStage stage;
  final QuestionRepository repository;
  const TrueFalseScreen({
    super.key,
    required this.stage,
    this.repository = const QuestionRepository(),
  });

  @override
  State<TrueFalseScreen> createState() => _TrueFalseScreenState();
}

/// A question that still makes sense with one proposed answer: not one that
/// points at its list of choices ("أي العبارتين"، "أي هذه"، "التالية") or
/// whose choices lean on each other ("كلاهما"، "جميع ما سبق").
bool isClaimQuestion(RaceQuestion q) =>
    !_listQuestion.hasMatch(q.text) && !q.options.any(_leaningOption.hasMatch);

final _listQuestion = RegExp(
  r'العبارتين|أيهما|أيّهما|أي هذه|أيّ هذه|واحدة من هذه|كلمة من هذه|التالية|مما يلي|مما يأتي',
);
final _leaningOption = RegExp(
  r'سبق|كلاهما|كليهما|الاثنان|الاثنين|تردان|لا شيء',
);

class _TrueFalseScreenState extends State<TrueFalseScreen> {
  /// Five claims in the first castle, one more each castle, up to ten.
  late final int count = min(10, 5 + widget.stage.cycle);

  /// Six seconds a claim at first, down to three and a half.
  late final int roundSeconds = (count * max(3.5, 6 - widget.stage.cycle * 0.5))
      .round();
  late final _random = widget.stage.random;

  List<RaceQuestion>? _questions;

  /// The proposed option of each question and whether it is the answer.
  final List<(int, bool)> _claims = [];
  bool _failed = false, _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 1000), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _index = 0, _correct = 0, _left = 0;
  bool? _lastRight;

  /// Wrong answers so far (the card shakes).
  int _wrong = 0;
  Timer? _timer;
  bool _paused = false;

  /// The explanation of the game; the clock waits while it is open.
  Future<void> _help({bool force = false}) async {
    _paused = true;
    await GameIntro.show(context, StageKind.trueFalse, force: force);
    _paused = false;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final questions = await pickStageQuestions(
        widget.stage,
        count: count,
        where: isClaimQuestion,
        repository: widget.repository,
        random: _random,
      );
      for (final q in questions) {
        final truth = _random.nextBool();
        final wrong = [
          for (var i = 0; i < q.options.length; i++)
            if (i != q.answer) i,
        ];
        _claims.add(
          truth
              ? (q.answer, true)
              : (wrong[_random.nextInt(wrong.length)], false),
        );
      }
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _left = roundSeconds;
      });
      await _help();
      if (!mounted) return;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _done || _paused) return;
        setState(() => _left--);
        if (_left <= 0) _finish();
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _say(bool right) {
    if (_done || _lastRight != null) return;
    final (_, truth) = _claims[_index];
    final ok = right == truth;
    unawaited(GameAudio.effect(ok ? 'correct' : 'wrong', volume: .6));
    setState(() {
      _lastRight = ok;
      if (ok) {
        _correct++;
      } else {
        _wrong++;
      }
    });
    Timer(const Duration(milliseconds: 650), () {
      if (!mounted || _done) return;
      setState(() {
        _lastRight = null;
        if (_index + 1 < _questions!.length) {
          _index++;
        } else {
          _finish();
        }
      });
    });
  }

  void _finish() {
    if (_done) return;
    _timer?.cancel();
    setState(() => _done = true);
    _revealSoon();
    unawaited(JourneyProgress.record(widget.stage, _stars));
  }

  /// Right answers needed for each star: 50%, 70% and 90% of the claims.
  int _need(int star) => (count * const [0, .5, .7, .9][star]).ceil();

  int get _stars => _correct >= _need(3)
      ? 3
      : _correct >= _need(2)
      ? 2
      : _correct >= _need(1)
      ? 1
      : 0;

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      // The title floats over the painted room (no black bar).
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text('⚡ المرحلة ${widget.stage.number}: صح ولا خطأ'),
        actions: [
          IconButton(
            key: const ValueKey('true-false-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () => _help(force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
        centerTitle: true,
        toolbarHeight: 40,
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Colors.black, blurRadius: 6)],
        ),
        iconTheme: const IconThemeData(
          color: Colors.white,
          shadows: [Shadow(color: Colors.black, blurRadius: 6)],
        ),
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_true_false.jpg',
        child: SafeArea(
          child: _failed
              ? const Center(child: Text('تعذّر تحميل الأسئلة. حاول مجددًا.'))
              : questions == null
              ? const Center(child: CircularProgressIndicator())
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'أصبت $_correct من $count.'
                          '${_stars == 0
                              ? ' تحتاج ${_need(1)} على الأقل.'
                              : _stars < 3
                              ? ' أصب ${_need(3)} لتأخذ ثلاث نجوم.'
                              : ' سرعة وذكاء! ⚡'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _claimView(questions[_index]),
        ),
      ),
    );
  }

  Widget _claimView(RaceQuestion question) {
    final (option, _) = _claims[_index];
    final flash = _lastRight;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '${_index + 1} / ${_questions!.length}',
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const Spacer(),
              Text(
                '⏱ $_left',
                key: const ValueKey('tf-clock'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: _left <= 10 ? Colors.redAccent : raceGold,
                ),
              ),
            ],
          ),
          LinearProgressIndicator(
            value: _left / roundSeconds,
            color: _left <= 10 ? Colors.redAccent : raceGold,
          ),
          const Spacer(),
          if (question.flagAsset case final asset?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Image.asset(asset, height: 150, fit: BoxFit.contain),
            ),
          Text(
            question.text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Nudge(
            shakes: _wrong,
            hops: _correct,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: flash == null
                    ? const Color(0xFF2E3B57)
                    : flash
                    ? Colors.green.shade700
                    : Colors.red.shade700,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: raceGold, width: 2),
              ),
              child: Text(
                'الجواب: ${question.options[option]}',
                key: const ValueKey('tf-claim'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, color: Colors.white),
              ),
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(child: _button('✔ صح', Colors.green.shade600, true)),
              const SizedBox(width: 12),
              Expanded(child: _button('✖ خطأ', Colors.red.shade600, false)),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _button(String label, Color color, bool right) => FilledButton(
    key: ValueKey(right ? 'tf-right' : 'tf-wrong'),
    onPressed: () => _say(right),
    style: FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 20),
      textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
    ),
    child: Text(label),
  );
}
