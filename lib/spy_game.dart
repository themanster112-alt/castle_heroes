import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'ordering_game.dart' show pickFreshForStage;
import 'motion.dart';
import 'race_game.dart';

/// One round: three words that share something and the spy's word.
class SpySet {
  final String id, age, spy, reason;
  final int level;
  final List<String> group;
  const SpySet(
    this.id,
    this.age,
    this.level,
    this.group,
    this.spy,
    this.reason,
  );

  factory SpySet.fromJson(Map<String, dynamic> json) => SpySet(
    json['id'] as String,
    json['age'] as String,
    json['level'] as int,
    List<String>.from(json['group'] as List),
    json['spy'] as String,
    json['reason'] as String,
  );

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');
}

/// "الجاسوس": four guards hold words; the spy's word does not belong.
/// Catch him in three rounds; every innocent guard accused costs a star.
class SpyScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own rounds.
  final List<SpySet>? sets;
  const SpyScreen({super.key, required this.stage, this.sets});

  @override
  State<SpyScreen> createState() => _SpyScreenState();
}

class _SpyScreenState extends State<SpyScreen> {
  static const count = 3;
  late final _random = widget.stage.random;
  List<SpySet>? _sets;
  int _index = 0, _mistakes = 0;

  /// Hints used (each sends one innocent guard away; two cost as much as a
  /// wrong guess), and whether this round had its hint.
  int _hints = 0;
  bool _roundHint = false;
  late List<String> _words;
  final Set<int> _innocent = {};
  bool _caught = false, _done = false;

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

  Future<void> _load() async {
    var all = widget.sets;
    if (all == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/spies.json'),
      ) as List;
      all = [
        for (final item in data)
          SpySet.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    }
    final mine = all.where((s) => s.fits(widget.stage.age)).toList();
    final sets = await pickFreshForStage(
      mine,
      widget.stage,
      count,
      (s) => s.level,
      (s) => s.id,
    );
    if (!mounted) return;
    setState(() => _sets = sets);
    _deal();
    if (mounted) await GameIntro.show(context, StageKind.spy);
  }

  void _deal() {
    final set = _sets![_index];
    _words = [...set.group, set.spy]..shuffle(_random);
    _innocent.clear();
    _caught = false;
    _roundHint = false;
  }

  /// Sends one innocent guard away (once a round).
  Future<void> _hint() async {
    if (_caught || _roundHint || _done) return;
    final free = await HelperChoice.ask(context, 'كل تلميحين ينقصان نجمة');
    if (free == null || !mounted) return;
    if (_caught || _roundHint || _done) return;
    final set = _sets![_index];
    final left = [
      for (var i = 0; i < 4; i++)
        if (_words[i] != set.spy && !_innocent.contains(i)) i,
    ];
    if (left.length <= 1) return;
    unawaited(GameAudio.effect('reveal'));
    setState(() {
      if (!free) _hints++;
      _roundHint = true;
      _innocent.add(left[_random.nextInt(left.length)]);
    });
  }

  void _accuse(int guard) {
    if (_caught || _innocent.contains(guard)) return;
    final set = _sets![_index];
    setState(() {
      if (_words[guard] == set.spy) {
        _caught = true;
      } else {
        _innocent.add(guard);
        _mistakes++;
      }
    });
    unawaited(GameAudio.effect(_caught ? 'spy_caught' : 'wrong'));
  }

  void _next() {
    if (_done) return;
    setState(() {
      if (_index + 1 < _sets!.length) {
        _index++;
        _deal();
      } else {
        _done = true;
        _revealSoon();
        unawaited(JourneyProgress.record(widget.stage, _stars));
      }
    });
  }

  /// No mistakes: 3 stars; one: 2; two or three: 1; more: none.
  int get _stars {
    final misses = _mistakes + _hints ~/ 2;
    return misses == 0
        ? 3
        : misses == 1
        ? 2
        : misses <= 3
        ? 1
        : 0;
  }

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('🕵️ المرحلة ${widget.stage.number}: الجاسوس'),
        actions: [
          IconButton(
            key: const ValueKey('spy-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.spy, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_spy.jpg',
        child: SafeArea(
          child: sets == null
              ? const Center(child: CircularProgressIndicator())
              : sets.isEmpty
              ? const Center(child: Text('لا توجد جولات الآن.'))
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint: _mistakes == 0
                          ? 'كشفت كل الجواسيس من أول مرة! 🕵️'
                          : 'اتهمت $_mistakes من الحرّاس الأبرياء. كل اتهام خاطئ ينقص نجمة.'
                                '${_hints == 0 ? '' : ' واستعملت $_hints تلميحات.'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _round(sets[_index]),
        ),
      ),
    );
  }

  Widget _round(SpySet set) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      children: [
        Text(
          'الجولة ${_index + 1} من ${_sets!.length} • الأخطاء: $_mistakes',
          style: const TextStyle(
            color: raceGold,
            fontSize: 16,
            shadows: [Shadow(blurRadius: 6)],
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'من الجاسوس؟ كلمته لا تنتمي إلى الباقين',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(blurRadius: 8)],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // Two rows of two guards; each picture is 2:3.
              final width = min(
                (box.maxWidth - 10) / 2,
                (box.maxHeight - 10) / 3,
              );
              return Center(
                child: AnimatedSwitcher(
                  duration: Duration(
                    milliseconds: reduceMotion(context) ? 0 : 500,
                  ),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  // The guards of the last round walk off; new ones come in.
                  transitionBuilder: (child, show) {
                    final coming = child.key == ValueKey('guards-$_index');
                    return FadeTransition(
                      opacity: show,
                      child: SlideTransition(
                        position: Tween(
                          begin: Offset(coming ? -.6 : .6, 0),
                          end: Offset.zero,
                        ).animate(show),
                        child: child,
                      ),
                    );
                  },
                  child: Wrap(
                    key: ValueKey('guards-$_index'),
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < 4; i++) _guard(i, set, width),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (!_caught)
          OutlinedButton(
            key: const ValueKey('spy-hint'),
            onPressed: _roundHint ? null : _hint,
            style: OutlinedButton.styleFrom(
              foregroundColor: raceGold,
              side: const BorderSide(color: raceGold),
              backgroundColor: const Color(0x9910192E),
            ),
            child: const Text('💡 أبعد حارسًا بريئًا (كل تلميحين = خطأ واحد)'),
          ),
        if (_caught) ...[
          Container(
            key: const ValueKey('spy-reason'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xE610192E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: raceGold),
            ),
            child: Text(
              '🕵️ أمسكت الجاسوس «${set.spy}»!\n${set.reason}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 17),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('spy-next'),
            onPressed: _next,
            style: FilledButton.styleFrom(
              backgroundColor: raceGold,
              foregroundColor: const Color(0xFF21170D),
              minimumSize: const Size.fromHeight(50),
            ),
            child: const Text('التالي', style: TextStyle(fontSize: 19)),
          ),
        ],
      ],
    ),
  );

  Widget _guard(int i, SpySet set, double width) {
    final word = _words[i];
    final isSpy = _caught && word == set.spy;
    final innocent = _innocent.contains(i);
    // Where the wooden sign sits on each picture (fractions).
    final (signTop, signHeight) = isSpy ? (.31, .18) : (.27, .18);
    final height = width * 1.5;
    return Nudge(
      shakes: innocent ? 1 : 0,
      hops: isSpy ? 1 : 0,
      child: GestureDetector(
        key: ValueKey('spy-guard-$i'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _accuse(i),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: innocent || (_caught && !isSpy) ? .45 : 1,
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 450),
                    // The caught spy's card turns over.
                    transitionBuilder: (child, turn) => AnimatedBuilder(
                      animation: turn,
                      child: child,
                      builder: (context, child) => Opacity(
                        opacity: turn.value < .5 ? 0 : 1,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0015)
                            ..rotateY((1 - turn.value) * pi),
                          child: child,
                        ),
                      ),
                    ),
                    child: Image.asset(
                      isSpy
                          ? 'assets/journey/spy.png'
                          : 'assets/journey/guard.png',
                      key: ValueKey(isSpy),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  top: height * signTop,
                  left: width * .2,
                  right: width * .2,
                  height: height * signHeight,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        word,
                        style: TextStyle(
                          fontSize: width * .13,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFFFFF4D6),
                          shadows: const [
                            Shadow(color: Color(0xFF1E0F02), blurRadius: 3),
                            Shadow(
                              color: Color(0xFF1E0F02),
                              offset: Offset(1, 1.5),
                              blurRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (innocent)
                  Positioned(
                    bottom: height * .05,
                    left: 0,
                    right: 0,
                    child: const Center(
                      child: Text(
                        '❌ بريء',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          shadows: [Shadow(blurRadius: 6)],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tests: the spy's place among the four guards.
  @visibleForTesting
  int get spyForTest => _words.indexOf(_sets![_index].spy);
}
