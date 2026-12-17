import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart';
import 'stage_questions.dart';

/// A photo question whose answer is in the picture itself ("لأي دولة هذا
/// العلم؟", "من هذا اللاعب؟"), not one that names the place and asks
/// something else about it (a capital, or a stadium's city).
bool isPictureQuestion(RaceQuestion q) {
  if (q.flagAsset == null) return false;
  final text = q.text;
  if (text.contains('«') || text.contains('عاصمة')) return false;
  return text.contains('هذا') ||
      text.contains('هذه') ||
      text.contains('هذي') ||
      text.contains('الظاهر');
}

/// "الصورة الغامضة": three to five blurred pictures to name from three choices.
/// Hints remove a wrong choice or uncover the whole picture; every two hints
/// in the round costs a star.
class MysteryPictureScreen extends StatefulWidget {
  final JourneyStage stage;
  final QuestionRepository repository;
  const MysteryPictureScreen({
    super.key,
    required this.stage,
    this.repository = const QuestionRepository(),
  });

  @override
  State<MysteryPictureScreen> createState() => _MysteryPictureScreenState();
}

class _MysteryPictureScreenState extends State<MysteryPictureScreen> {
  /// Three pictures in the first castle, one more each castle, up to five.
  late final int count = min(5, 3 + widget.stage.cycle);

  /// Lighter blur (owner's choice, again 2026-12-03): 4, a little more in
  /// later cycles.
  late final double _blur = 4.0 + min(widget.stage.cycle, 4) * 1.0;
  late final int _toPass = (count * .6).ceil();
  late final _random = widget.stage.random;

  List<RaceQuestion>? _questions;
  bool _failed = false, _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 500), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _index = 0, _correct = 0, _hints = 0, _wrong = 0;

  /// Wrong answers that end the stage at once: it must be played again.
  /// Everyone may miss two of five pictures (three right pass); with fewer
  /// pictures the second wrong answer ends the stage.
  late final int _mostWrong = count >= 5 ? 3 : 2;

  /// This picture: one choice removed, uncovered, the answer.
  bool _uncovered = false;
  int? _removed, _chosen;
  late List<int> _order;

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
        anyLevel: true,
        where: isPictureQuestion,
        repository: widget.repository,
        random: _random,
      );
      if (!mounted) return;
      setState(() => _questions = questions);
      _startPicture();
      if (mounted) await GameIntro.show(context, StageKind.eagleEye);
      // Failed twice in a row: a word of help before the third try.
      if (!widget.stage.daily && await _failsInARow() >= 2 && mounted) {
        await GameIntro.tip(
          context,
          '💡 نصيحة قبل المحاولة',
          'التلميح الأول مجاني!\n'
              'اضغط «احذف خيارًا» لتبقى أمامك إجابتان فقط.\n'
              'وتذكّر: يمكنك أن تخطئ '
              '${_mostWrong == 3 ? 'مرتين' : 'مرة واحدة'} فقط.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  static const _failsKey = 'mystery_fails_v1';
  String get _failId => '${widget.stage.age.name}_${widget.stage.number}';

  /// Tries of this stage that failed one after the other (a pass clears it).
  Future<int> _failsInARow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_failsKey) ?? '{}') as Map;
      return (saved[_failId] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _countResult(bool failed) async {
    if (widget.stage.daily) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = Map<String, dynamic>.from(
        jsonDecode(prefs.getString(_failsKey) ?? '{}') as Map,
      );
      if (failed) {
        saved[_failId] = ((saved[_failId] as int?) ?? 0) + 1;
      } else {
        saved.remove(_failId);
      }
      await prefs.setString(_failsKey, jsonEncode(saved));
    } catch (_) {}
  }

  void _startPicture() {
    final question = _questions![_index];
    _order = List.generate(question.options.length, (i) => i)..shuffle(_random);
    _uncovered = false;
    _removed = null;
    _chosen = null;
  }

  Future<void> _useHint(int hint) async {
    if (_chosen != null) return;
    final free = await HelperChoice.ask(context, 'كل تلميحين ينقصان نجمة');
    if (free == null || !mounted || _chosen != null) return;
    final question = _questions![_index];
    if (hint != 1) unawaited(GameAudio.effect('reveal'));
    setState(() {
      if (!free) _hints++;
      switch (hint) {
        case 1:
          _removed = [
            for (final i in _order)
              if (i != question.answer) i,
          ].first;
        default:
          _uncovered = true;
      }
    });
  }

  void _answer(int option) {
    if (_done || _chosen != null || option == _removed) return;
    final right = option == _questions![_index].answer;
    unawaited(GameAudio.effect(right ? 'correct' : 'wrong'));
    setState(() {
      _chosen = option;
      if (right) {
        _correct++;
      } else {
        _wrong++;
      }
    });
    Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() {
        if (_wrong < _mostWrong && _index + 1 < _questions!.length) {
          _index++;
          _startPicture();
        } else {
          _done = true;
          _revealSoon();
          unawaited(JourneyProgress.record(widget.stage, _stars));
          unawaited(_countResult(_stars == 0));
        }
      });
    });
  }

  /// Passing gives at least one star; hints and mistakes take the others.
  int get _stars {
    final total = _questions?.length ?? count;
    if (_wrong >= _mostWrong || _correct < min(_toPass, total)) return 0;
    return max(1, 3 - _hints ~/ 2 - (total - _correct));
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('🔍 المرحلة ${widget.stage.number}: الصورة الغامضة'),
        actions: [
          IconButton(
            key: const ValueKey('mystery-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.eagleEye, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_mystery.jpg',
        child: SafeArea(
          child: _failed
              ? const Center(child: Text('تعذّر تحميل الصور. حاول مجددًا.'))
              : questions == null
              ? const Center(child: CircularProgressIndicator())
              : questions.isEmpty
              ? const Center(child: Text('لا توجد صور متاحة الآن.'))
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'عرفت $_correct من ${questions.length} صور، واستعملت $_hints تلميحات.'
                          '${_stars == 0
                              ? _wrong >= _mostWrong
                                    ? ' أخطأت $_wrong مرات، أعد المرحلة.'
                                    : ' تحتاج $_toPass صور على الأقل.'
                              : _stars < 3
                              ? ' كل تلميحين أو خطأ ينقص نجمة.'
                              : ' عين الصقر! 🦅'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _pictureView(questions[_index]),
        ),
      ),
    );
  }

  Widget _pictureView(RaceQuestion question) {
    final answered = _chosen != null;
    final sigma = answered || _uncovered ? 0.0 : _blur;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'الصورة ${_index + 1} من ${_questions!.length} • التلميحات: $_hints',
            textAlign: TextAlign.center,
            style: const TextStyle(color: raceGold, fontSize: 16),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 230,
              child: TweenAnimationBuilder<double>(
                // A new picture starts blurred (no fade from the clear one).
                key: ValueKey(_index),
                tween: Tween(end: sigma),
                duration: const Duration(milliseconds: 600),
                builder: (context, value, child) => ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: value,
                    sigmaY: value,
                    tileMode: TileMode.decal,
                  ),
                  child: child,
                ),
                child: Image.asset(
                  question.flagAsset!,
                  key: const ValueKey('mystery-image'),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            question.text,
            key: const ValueKey('mystery-prompt'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, color: Colors.white),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _hintButton(1, '💡 احذف خيارًا', _removed != null),
              _hintButton(2, '💡 أظهر الصورة', _uncovered),
            ],
          ),
          const SizedBox(height: 12),
          // The answers come a moment after the picture and its question.
          AnswerPauseBuilder(
            resetKey: _index,
            pause: AnswerPause.short,
            builder: (context, shown) => AnswersGate(
              shown: shown,
              children: [
                for (final option in _order)
                  if (option != _removed)
                    Nudge(
                      // The chosen answer shakes when wrong, hops when right.
                      shakes: option == _chosen && option != question.answer
                          ? 1
                          : 0,
                      hops: option == _chosen && option == question.answer
                          ? 1
                          : 0,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FilledButton(
                          key: ValueKey('mystery-option-$option'),
                          onPressed: answered ? null : () => _answer(option),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.all(14),
                            backgroundColor: const Color(0xFF2E3B57),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white,
                            disabledBackgroundColor: option == question.answer
                                ? Colors.green.shade700
                                : option == _chosen
                                ? Colors.red.shade700
                                : const Color(0xFF34405A),
                          ),
                          child: Text(
                            question.options[option],
                            style: const TextStyle(fontSize: 18),
                          ),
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

  Widget _hintButton(int hint, String label, bool used) => OutlinedButton(
    key: ValueKey('mystery-hint-$hint'),
    onPressed: used || _chosen != null ? null : () => _useHint(hint),
    style: OutlinedButton.styleFrom(
      foregroundColor: raceGold,
      side: const BorderSide(color: raceGold),
    ),
    child: Text(label),
  );
}
