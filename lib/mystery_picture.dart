import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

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
/// Hints clear the picture a little, remove a wrong choice or uncover the
/// whole picture; every hint used in the round costs a star.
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
  late final double _blur = 14.0 + min(widget.stage.cycle, 4) * 2;
  late final int _toPass =
      (count * (widget.stage.age == WarriorAge.child ? .6 : .65)).ceil();
  late final _random = widget.stage.random;

  List<RaceQuestion>? _questions;
  bool _failed = false, _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 500), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _index = 0, _correct = 0, _hints = 0;

  /// This picture: clearer, one choice removed, uncovered, the answer.
  bool _clearer = false, _uncovered = false;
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
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _startPicture() {
    final question = _questions![_index];
    _order = List.generate(question.options.length, (i) => i)..shuffle(_random);
    _clearer = false;
    _uncovered = false;
    _removed = null;
    _chosen = null;
  }

  void _useHint(int hint) {
    if (_chosen != null) return;
    final question = _questions![_index];
    if (hint != 1) unawaited(GameAudio.effect('reveal'));
    setState(() {
      _hints++;
      switch (hint) {
        case 0:
          _clearer = true;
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
      if (right) _correct++;
    });
    Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() {
        if (_index + 1 < _questions!.length) {
          _index++;
          _startPicture();
        } else {
          _done = true;
          _revealSoon();
          unawaited(JourneyProgress.record(widget.stage, _stars));
        }
      });
    });
  }

  /// Passing gives at least one star; hints and mistakes take the others.
  int get _stars {
    final total = _questions?.length ?? count;
    if (_correct < min(_toPass, total)) return 0;
    return max(1, 3 - _hints - (total - _correct));
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      appBar: AppBar(
        title: Text('🔍 المرحلة ${widget.stage.number}: الصورة الغامضة'),
        centerTitle: true,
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
                              ? ' تحتاج $_toPass صور على الأقل.'
                              : _stars < 3
                              ? ' كل تلميح أو خطأ ينقص نجمة.'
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
    final sigma = answered || _uncovered ? 0.0 : (_clearer ? _blur / 3 : _blur);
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
              _hintButton(0, '💡 وضّح الصورة', _clearer),
              _hintButton(1, '💡 احذف خيارًا', _removed != null),
              _hintButton(2, '💡 اكشف الصورة', _uncovered),
            ],
          ),
          const SizedBox(height: 12),
          for (final option in _order)
            if (option != _removed)
              Nudge(
                // The chosen answer shakes when wrong, hops when right.
                shakes: option == _chosen && option != question.answer ? 1 : 0,
                hops: option == _chosen && option == question.answer ? 1 : 0,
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
