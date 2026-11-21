import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'journey.dart';
import 'question_history.dart';
import 'race_game.dart';

/// Six quick questions for the journey stages whose own game is not built
/// yet. Picture questions come first in "عين الصقر"; harder questions come
/// with later cycles.
class StageQuizScreen extends StatefulWidget {
  final JourneyStage stage;
  final QuestionRepository repository;
  const StageQuizScreen({
    super.key,
    required this.stage,
    this.repository = const QuestionRepository(),
  });

  @override
  State<StageQuizScreen> createState() => _StageQuizScreenState();
}

class _StageQuizScreenState extends State<StageQuizScreen> {
  static const count = 6, seconds = 15;
  List<RaceQuestion>? _questions;
  bool _failed = false;
  int _index = 0, _correct = 0, _left = seconds;
  int? _chosen;
  late List<int> _order;
  Timer? _timer;
  bool _done = false;
  final _random = Random();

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

  /// Levels by cycle: easy and medium first, then medium and hard.
  Set<int> get _levels => switch (widget.stage.cycle) {
    0 => {1, 2},
    1 => {1, 2, 3},
    _ => {2, 3},
  };

  Future<void> _load() async {
    try {
      final bank = await widget.repository.load(widget.stage.age);
      final history = await QuestionHistory.load();
      final seen = history.seen.toSet();
      final pool =
          bank.questions.where((q) => _levels.contains(q.level ?? 2)).toList()
            ..shuffle(_random);
      // Unseen questions first; pictures first for "عين الصقر".
      pool.sort((a, b) {
        if (widget.stage.kind == StageKind.eagleEye) {
          final pa = a.flagAsset != null ? 0 : 1,
              pb = b.flagAsset != null ? 0 : 1;
          if (pa != pb) return pa - pb;
        }
        return (seen.contains(a.normalizedText) ? 1 : 0) -
            (seen.contains(b.normalizedText) ? 1 : 0);
      });
      final chosen = pool.take(count).toList();
      for (final q in chosen) {
        unawaited(history.record(q.normalizedText));
      }
      if (!mounted) return;
      setState(() => _questions = chosen);
      _start();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _start() {
    final question = _questions![_index];
    _order = List.generate(question.options.length, (i) => i)..shuffle(_random);
    _chosen = null;
    _left = seconds;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _answer(-1);
    });
  }

  void _answer(int option) {
    if (_chosen != null) return;
    _timer?.cancel();
    final question = _questions![_index];
    setState(() {
      _chosen = option;
      if (option == question.answer) _correct++;
    });
    Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      if (_index + 1 < _questions!.length) {
        setState(() => _index++);
        _start();
      } else {
        setState(() => _done = true);
        unawaited(JourneyProgress.record(widget.stage, _stars));
      }
    });
  }

  /// Six right: 3 stars; five: 2; four: 1.
  int get _stars => _correct >= count
      ? 3
      : _correct >= count - 1
      ? 2
      : _correct >= count - 2
      ? 1
      : 0;

  @override
  Widget build(BuildContext context) {
    final kind = widget.stage.kind;
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      appBar: AppBar(
        title: Text(
          '${kind.emoji} المرحلة ${widget.stage.number}: ${kind.title}',
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _failed
            ? Center(
                child: FilledButton(
                  onPressed: () {
                    setState(() => _failed = false);
                    _load();
                  },
                  child: const Text('تعذّر تحميل الأسئلة • حاول مجددًا'),
                ),
              )
            : questions == null
            ? const Center(child: CircularProgressIndicator())
            : _done
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: StageResultCard(
                    stage: widget.stage,
                    stars: _stars,
                    hint:
                        'أجبت عن $_correct من ${questions.length} إجابات صحيحة.'
                        '${_stars == 0 ? ' تحتاج ${count - 2} على الأقل.' : ''}',
                    onNext: () => Navigator.pop(context, 'next'),
                    onMap: () => Navigator.pop(context),
                    onRetry: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<String>(
                        builder: (_) => StageQuizScreen(stage: widget.stage),
                      ),
                    ),
                  ),
                ),
              )
            : _questionView(questions[_index]),
      ),
    );
  }

  Widget _questionView(RaceQuestion question) => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'السؤال ${_index + 1} من ${_questions!.length} • ⏱ $_left',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _left <= 5 ? Colors.redAccent : raceGold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 12),
        if (question.flagAsset case final asset?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(asset, height: 180, fit: BoxFit.contain),
            ),
          ),
        Text(
          question.text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, color: Colors.white),
        ),
        const SizedBox(height: 16),
        for (final option in _order)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FilledButton(
              key: ValueKey('quiz-option-$option'),
              onPressed: _chosen == null ? () => _answer(option) : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.all(14),
                disabledBackgroundColor: _chosen == null
                    ? null
                    : option == question.answer
                    ? Colors.green.shade700
                    : option == _chosen
                    ? Colors.red.shade700
                    : const Color(0xFF34405A),
                disabledForegroundColor: Colors.white,
                backgroundColor: const Color(0xFF2E3B57),
                foregroundColor: Colors.white,
              ),
              child: Text(
                question.options[option],
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ),
        if (_chosen != null && question.explanation != null)
          Text(
            '💡 ${question.explanation}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
      ],
    ),
  );
}
