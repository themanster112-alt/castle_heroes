import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_intro.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'plural_game.dart' show pickWordsForStage;
import 'race_game.dart';

/// Two words that are opposites.
class AntonymPair {
  final String id, age, a, b;
  final int level;

  /// Pairs of the same idea in other forms (big/small, bigger/smaller) share
  /// a group: a trap is never made between two of them.
  final String? group;
  const AntonymPair(
    this.id,
    this.age,
    this.level,
    this.a,
    this.b, [
    this.group,
  ]);

  factory AntonymPair.fromJson(Map<String, dynamic> json) => AntonymPair(
    json['id'] as String,
    json['age'] as String,
    json['level'] as int,
    json['a'] as String,
    json['b'] as String,
    json['g'] as String?,
  );

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');
}

/// One question of the race: two words, and whether they are opposites.
class AntonymQuestion {
  final String first, second;
  final bool opposite;
  final int level;
  const AntonymQuestion(this.first, this.second, this.opposite, this.level);
}

/// Seconds to answer one question, by level.
int antonymSeconds(int level) => switch (level) {
  1 => 8,
  2 => 6,
  _ => 5,
};

/// The questions of a stage: half real opposites, half traps (a word with
/// the opposite of another word). A trap is never a pair that the lists know
/// as opposites, in either order.
List<AntonymQuestion> buildAntonymQuestions(
  List<AntonymPair> picked,
  List<AntonymPair> everyone,
  Random random,
) {
  final known = <String>{
    for (final p in everyone) ...['${p.a}|${p.b}', '${p.b}|${p.a}'],
  };
  final half = (picked.length + 1) ~/ 2;
  final questions = <AntonymQuestion>[];
  for (var i = 0; i < picked.length; i++) {
    final p = picked[i];
    if (i < half) {
      final flip = random.nextBool();
      questions.add(
        AntonymQuestion(flip ? p.b : p.a, flip ? p.a : p.b, true, p.level),
      );
      continue;
    }
    // A trap: p's word with a word of another pair, the nearest that works.
    final start = everyone.indexOf(p);
    for (var step = 1; step <= everyone.length; step++) {
      final other = everyone[(max(0, start) + step * 7) % everyone.length];
      final mine = random.nextBool() ? p.a : p.b;
      final theirs = random.nextBool() ? other.a : other.b;
      if (mine == theirs || known.contains('$mine|$theirs')) continue;
      if (p.group != null && p.group == other.group) continue;
      final flip = random.nextBool();
      questions.add(
        AntonymQuestion(
          flip ? theirs : mine,
          flip ? mine : theirs,
          false,
          p.level,
        ),
      );
      break;
    }
  }
  return questions..shuffle(random);
}

/// "سباق الأضداد": two words appear; are they opposites? Answer before the
/// time runs out. A wrong answer or a late one is a mistake.
class AntonymScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own pairs, and a time that does not run out.
  final List<AntonymPair>? pairs;
  final int? seconds;
  const AntonymScreen({
    super.key,
    required this.stage,
    this.pairs,
    this.seconds,
  });

  @override
  State<AntonymScreen> createState() => _AntonymScreenState();
}

class _AntonymScreenState extends State<AntonymScreen> {
  static const count = 5;
  late final _random = widget.stage.random;
  List<AntonymQuestion>? _questions;
  int _index = 0, _right = 0, _wrongs = 0;

  /// null while waiting; true or false after an answer (false also when late).
  bool? _correct;
  bool _late = false;
  bool _done = false;

  Timer? _clock;
  double _left = 1;
  double _total = 1;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 600), () {
    if (mounted) setState(() => _reveal = true);
  });

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    var all = widget.pairs;
    if (all == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/antonyms.json'),
      ) as List;
      all = [
        for (final item in data)
          AntonymPair.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    }
    final mine = all.where((p) => p.fits(widget.stage.age)).toList()
      ..sort((a, b) => a.level.compareTo(b.level));
    final picked = pickWordsForStage(
      mine,
      widget.stage,
      count,
      (p) => p.level,
      firstSection: 7,
    );
    final questions = buildAntonymQuestions(picked, mine, _random);
    if (!mounted) return;
    setState(() => _questions = questions);
    if (questions.isEmpty) return;
    // The clock starts after the explanation.
    await GameIntro.show(context, StageKind.antonyms);
    if (mounted) _ask();
  }

  void _ask() {
    _correct = null;
    _late = false;
    _total = (widget.seconds ?? antonymSeconds(_questions![_index].level))
        .toDouble();
    _left = _total;
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || _correct != null) return;
      setState(() => _left -= .1);
      if (_left <= 0) _answer(null);
    });
  }

  /// [yes]: the player said "opposites"; null: time ran out.
  void _answer(bool? yes) {
    if (_correct != null || _done) return;
    _clock?.cancel();
    final q = _questions![_index];
    final good = yes != null && yes == q.opposite;
    unawaited(GameAudio.effect(good ? 'correct' : 'wrong'));
    setState(() {
      _correct = good;
      _late = yes == null;
      if (good) {
        _right++;
      } else {
        _wrongs++;
      }
    });
    Timer(Duration(milliseconds: good ? 700 : 1500), _next);
  }

  void _next() {
    if (!mounted || _done) return;
    setState(() {
      if (_index + 1 < _questions!.length) {
        _index++;
        _ask();
      } else {
        _done = true;
        _revealSoon();
        unawaited(JourneyProgress.record(widget.stage, _stars));
      }
    });
  }

  /// All five right: 3 stars; four: 2; three: 1.
  int get _stars {
    final n = _questions?.length ?? count;
    return _right >= n * .9
        ? 3
        : _right >= n * .7
        ? 2
        : _right >= n * .5
        ? 1
        : 0;
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text(
          widget.stage.daily
              ? '🏁 سباق الأضداد'
              : '🏁 المرحلة ${widget.stage.number}: سباق الأضداد',
        ),
        actions: [
          IconButton(
            key: const ValueKey('antonym-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.antonyms, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_antonyms.jpg',
        child: SafeArea(
          child: questions == null
              ? const Center(child: CircularProgressIndicator())
              : questions.isEmpty
              ? const Center(child: Text('لا توجد أسئلة الآن.'))
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'أجبت صح عن $_right من ${questions.length}.'
                          '${_stars == 3 ? ' سريع وذكي! 🏁' : ' انتبه للفخاخ: كلمتان قد تبدوان ضدّين وليستا كذلك.'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _round(questions[_index]),
        ),
      ),
    );
  }

  Widget _round(AntonymQuestion q) {
    const shadow = [Shadow(blurRadius: 8)];
    final answered = _correct != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'السؤال ${_index + 1} من ${_questions!.length}'
              ' • الصح: $_right • الخطأ: $_wrongs',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: raceGold,
                fontSize: 16,
                shadows: shadow,
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                key: const ValueKey('antonym-time'),
                value: (_left / _total).clamp(0, 1),
                minHeight: 10,
                backgroundColor: Colors.white24,
                color: _left / _total < .35
                    ? Colors.redAccent
                    : const Color(0xFFFFC928),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'هل هاتان الكلمتان ضدّان؟',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.bold,
                shadows: shadow,
              ),
            ),
            const SizedBox(height: 12),
            Nudge(
              shakes: _wrongs,
              hops: _right,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 22,
                  horizontal: 8,
                ),
                decoration: BoxDecoration(
                  color: answered
                      ? (_correct!
                            ? const Color(0xE62E7D4F)
                            : const Color(0xE68E3030))
                      : const Color(0xD910192E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: raceGold, width: 2),
                ),
                child: Row(
                  children: [
                    Expanded(child: _word(q.first, 'antonym-first')),
                    Text(
                      answered ? (q.opposite ? '↔' : '≠') : '؟',
                      style: const TextStyle(
                        color: raceGold,
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Expanded(child: _word(q.second, 'antonym-second')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: Center(
                child: Text(
                  !answered
                      ? ''
                      : _late
                      ? '⏰ انتهى الوقت! ${q.opposite ? 'كانتا ضدّين' : 'لم تكونا ضدّين'}'
                      : _correct!
                      ? '✅ أحسنت!'
                      : q.opposite
                      ? '❌ كانتا ضدّين'
                      : '❌ ليستا ضدّين، هذا فخ',
                  key: const ValueKey('antonym-clue'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    shadows: shadow,
                    color: _correct == true
                        ? Colors.greenAccent
                        : Colors.redAccent,
                  ),
                ),
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('antonym-no'),
                    onPressed: answered ? null : () => _answer(false),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFC0392B),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(72),
                    ),
                    child: const Text(
                      '✗ ليسا ضدّين',
                      style: TextStyle(fontSize: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('antonym-yes'),
                    onPressed: answered ? null : () => _answer(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2E9E5B),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(72),
                    ),
                    child: const Text(
                      '✓ ضدّان',
                      style: TextStyle(fontSize: 20),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _word(String text, String key) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      key: ValueKey(key),
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 30,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  /// Tests: the question on the screen.
  @visibleForTesting
  AntonymQuestion get currentForTest => _questions![_index];
}
