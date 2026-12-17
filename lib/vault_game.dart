import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart';
import 'stage_questions.dart';
import 'question_report.dart';

/// A question whose choices are all whole numbers: its answer is a code.
bool isVaultQuestion(RaceQuestion q) =>
    q.flagUrl == null &&
    q.options.every((o) => RegExp(r'^\s*[0-9]+\s*$').hasMatch(o));

/// The range a vault shows around its code, and the tries it allows. Three
/// tries are too few to find the code by halving the range, so knowing the
/// answer is what opens the vault.
(int, int, int) vaultRange(int code, Random random) {
  final width = code <= 10
      ? 10
      : code <= 30
      ? 20
      : code <= 100
      ? 30
      : 40;
  final low = max(0, code - random.nextInt(width + 1));
  return (low, low + width, 3);
}

/// "قفل الخزنة": three vaults; each question's numeric answer is the code.
/// A wrong code tells the player "bigger" or "smaller" and narrows the dial.
class VaultScreen extends StatefulWidget {
  final JourneyStage stage;
  final QuestionRepository repository;
  final Random? random;
  const VaultScreen({
    super.key,
    required this.stage,
    this.repository = const QuestionRepository(),
    this.random,
  });

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  static const count = 3;
  late final Random _random = widget.random ?? widget.stage.random;
  List<RaceQuestion>? _questions;
  bool _failed = false, _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 600), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _index = 0, _points = 0, _opened = 0;

  /// Wrong codes so far (the clue shakes).
  int _wrongCodes = 0;

  /// This vault: its code, the dial's range, the guess, tries left.
  late int _code, _low, _high, _guess, _triesLeft, _tries;
  String? _clue;

  /// The one helper of a vault (narrows the dial), and whether it cost a
  /// point (not when an ad paid for it).
  bool _helped = false, _helpPaid = false;

  /// null while playing; true when opened, false when out of tries.
  bool? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final questions = await pickStageQuestions(
        widget.stage,
        count: count,
        where: isVaultQuestion,
        repository: widget.repository,
        random: _random,
      );
      if (!mounted) return;
      setState(() => _questions = questions);
      if (questions.isNotEmpty) {
        _startVault();
        // The first time, how a vault opens (it needs the question's answer).
        if (mounted) await GameIntro.show(context, StageKind.vault);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _startVault() {
    final q = _questions![_index];
    _code = int.parse(q.options[q.answer].trim());
    final (low, high, tries) = vaultRange(_code, _random);
    _low = low;
    _high = high;
    _triesLeft = tries;
    _tries = 0;
    _guess = (low + high) ~/ 2;
    _clue = null;
    _helped = false;
    _helpPaid = false;
    _result = null;
  }

  /// "ضيّق المجال": the dial keeps half of its range, the code inside. The
  /// vault then gives one point at most, unless an ad paid for the help.
  Future<void> _narrow() async {
    if (_result != null || _helped || _high - _low <= 3) return;
    final free = await HelperChoice.ask(context, 'ينقص نقطة');
    if (free == null || !mounted) return;
    if (_result != null || _helped || _high - _low <= 3) return;
    setState(() {
      _helped = true;
      _helpPaid = !free;
      final half = max(2, (_high - _low) ~/ 2);
      final low = (_code - _random.nextInt(half + 1)).clamp(_low, _high - half);
      _low = low;
      _high = low + half;
      _guess = (_low + _high) ~/ 2;
    });
  }

  void _try() {
    if (_result != null) return;
    setState(() {
      _tries++;
      _triesLeft--;
      if (_guess == _code) {
        unawaited(GameAudio.effect('vault_open'));
        _result = true;
        _opened++;
        _points += _tries == 1 && !_helpPaid ? 2 : 1;
      } else {
        if (_guess < _code) {
          _low = _guess + 1;
          _clue = '⬆️ الرمز أكبر من $_guess';
        } else {
          _high = _guess - 1;
          _clue = '⬇️ الرمز أصغر من $_guess';
        }
        _guess = (_low + _high) ~/ 2;
        _wrongCodes++;
        if (_triesLeft == 0) _result = false;
      }
    });
  }

  void _next() {
    if (_done) return;
    setState(() {
      if (_index + 1 < _questions!.length) {
        _index++;
        _startVault();
      } else {
        _done = true;
        _revealSoon();
        unawaited(JourneyProgress.record(widget.stage, _stars));
      }
    });
  }

  /// Two points a vault opened at the first try, one when opened later.
  int get _stars {
    final most = (_questions?.length ?? count) * 2;
    if (_opened < min(2, _questions?.length ?? count)) return 0;
    return _points == most
        ? 3
        : _points >= most / 2
        ? 2
        : 1;
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('🔐 المرحلة ${widget.stage.number}: قفل الخزنة'),
        actions: [
          IconButton(
            key: const ValueKey('vault-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.vault, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_vault.jpg',
        child: SafeArea(
          child: _failed
              ? const Center(child: Text('تعذّر تحميل الأسئلة. حاول مجددًا.'))
              : questions == null
              ? const Center(child: CircularProgressIndicator())
              : questions.isEmpty
              ? const Center(child: Text('لا توجد خزائن الآن.'))
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'فتحت $_opened من ${questions.length} خزائن.'
                          '${_stars == 3 ? ' لصّ محترف! 💰' : ' افتحها من أول محاولة لتأخذ نجومًا أكثر.'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _vaultView(questions[_index]),
        ),
      ),
    );
  }

  Widget _vaultView(RaceQuestion question) {
    final playing = _result == null;
    const shadow = [Shadow(blurRadius: 8)];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'الخزنة ${_index + 1} من ${_questions!.length} • المحاولات الباقية: $_triesLeft',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: raceGold,
              fontSize: 16,
              shadows: shadow,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xD910192E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: raceGold),
            ),
            child: Column(
              children: [
                const Text(
                  '🔐 رمز الخزنة هو جواب هذا السؤال',
                  key: ValueKey('vault-hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: raceGold, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Text(
                  question.text,
                  key: const ValueKey('vault-question'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // The vault and its dial come a moment after the question.
          AnswerPauseBuilder(
            resetKey: _index,
            pause: AnswerPause.short,
            builder: (context, shown) => AnswersGate(
              shown: shown,
              children: [
                SizedBox(
                  height: 170,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 500),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Image.asset(
                      _result == true
                          ? 'assets/journey/vault_open.png'
                          : 'assets/journey/vault_closed.png',
                      key: ValueKey(_result == true),
                    ),
                  ),
                ),
                Nudge(
                  shakes: _wrongCodes,
                  hops: _opened,
                  child: SizedBox(
                    height: 30,
                    child: Text(
                      _result == true
                          ? '💰 فُتحت الخزنة! الرمز $_code'
                          : _result == false
                          ? '🔒 انتهت المحاولات. الرمز كان $_code'
                          : _clue ?? 'الرمز بين $_low و $_high',
                      key: const ValueKey('vault-clue'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        shadows: shadow,
                        color: _result == true
                            ? Colors.greenAccent
                            : _result == false
                            ? Colors.redAccent
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
                if (!playing) ReportQuestionButton(question: question),
                if (playing) ...[
                  if (_clue != null)
                    Text(
                      'الرمز بين $_low و $_high',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        shadows: shadow,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _step(-1),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF14100B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: raceGold, width: 2),
                          ),
                          child: Text(
                            '$_guess',
                            key: const ValueKey('vault-guess'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                              color: raceGold,
                              letterSpacing: 4,
                            ),
                          ),
                        ),
                      ),
                      _step(1),
                    ],
                  ),
                  if (_high > _low)
                    Slider(
                      value: _guess.toDouble(),
                      min: _low.toDouble(),
                      max: _high.toDouble(),
                      divisions: _high - _low,
                      activeColor: raceGold,
                      onChanged: (v) => setState(() => _guess = v.round()),
                    ),
                  if (!_helped && _high - _low > 3)
                    OutlinedButton.icon(
                      key: const ValueKey('vault-narrow'),
                      onPressed: _narrow,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: raceGold,
                        side: const BorderSide(color: raceGold),
                        backgroundColor: const Color(0x9910192E),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Text('💡'),
                      label: const Text('ضيّق المجال'),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: const ValueKey('vault-try'),
                    onPressed: _try,
                    style: FilledButton.styleFrom(
                      backgroundColor: raceGold,
                      foregroundColor: const Color(0xFF21170D),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.key),
                    label: const Text(
                      'افتح الخزنة',
                      style: TextStyle(fontSize: 20),
                    ),
                  ),
                ] else
                  FilledButton(
                    key: const ValueKey('vault-next'),
                    onPressed: _next,
                    style: FilledButton.styleFrom(
                      backgroundColor: raceGold,
                      foregroundColor: const Color(0xFF21170D),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: const Text('التالي', style: TextStyle(fontSize: 20)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The − and + buttons, held inside the dial's range.
  Widget _step(int by) => IconButton.filled(
    key: ValueKey(by < 0 ? 'vault-minus' : 'vault-plus'),
    onPressed: () {
      unawaited(GameAudio.effect('vault_dial'));
      setState(() => _guess = (_guess + by).clamp(_low, _high));
    },
    style: IconButton.styleFrom(
      backgroundColor: const Color(0xFF2E3B57),
      foregroundColor: raceGold,
      minimumSize: const Size(56, 56),
    ),
    icon: Icon(by < 0 ? Icons.remove : Icons.add, size: 30),
  );

  @visibleForTesting
  int get codeForTest => _code;
  @visibleForTesting
  int get lowForTest => _low;
  @visibleForTesting
  int get highForTest => _high;
  @visibleForTesting
  int get pointsForTest => _points;

  /// Tests: dials the right code.
  @visibleForTesting
  void dialCodeForTest([int off = 0]) => setState(() => _guess = _code + off);
}
