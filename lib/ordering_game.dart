import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'question_history.dart';
import 'motion.dart';
import 'race_game.dart';

/// One ordering set: four cards in their right order (the data's order).
class OrderingSet {
  final String id, prompt, age;
  final int level;
  final List<(String, String?)> items;
  const OrderingSet(this.id, this.prompt, this.age, this.level, this.items);

  factory OrderingSet.fromJson(Map<String, dynamic> json) => OrderingSet(
    json['id'] as String,
    json['prompt'] as String,
    json['age'] as String,
    json['level'] as int,
    [
      for (final item in json['items'] as List)
        (item['text'] as String, item['note'] as String?),
    ],
  );

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');
}

/// The sets with each topic (the prompt's second word: السور، الأشهر،
/// الكواكب...) spread evenly along the list, so the many sets of one topic
/// added together (the suras) do not come one stage after another.
List<OrderingSet> spreadTopics(List<OrderingSet> sets) {
  final groups = <String, List<OrderingSet>>{};
  for (final set in sets) {
    final words = set.prompt.split(' ');
    groups
        .putIfAbsent(words.length > 1 ? words[1] : set.prompt, () => [])
        .add(set);
  }
  final topics = groups.keys.toList();
  final placed = [
    for (final (t, topic) in topics.indexed)
      for (final (i, set) in groups[topic]!.indexed)
        ((i + .5) / groups[topic]!.length, t, set),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final p in placed) p.$3];
}

/// Like [pickForStage], but sets the player has not played come first (a
/// replayed stage brings new ones), and the chosen ones count as played.
/// The daily challenge stays the same for everyone.
Future<List<T>> pickFreshForStage<T>(
  List<T> all,
  JourneyStage stage,
  int count,
  int Function(T) level,
  String Function(T) id,
) async {
  if (stage.daily) return pickForStage(all, stage, count, level);
  // Every set of the right levels, starting at this section's slice.
  final ring = pickForStage(all, stage, count, level, whole: true);
  final history = await QuestionHistory.load();
  final seen = history.seen.toSet();
  String key(T item) => 'journey:${id(item)}';
  final chosen = [
    ...ring.where((item) => !seen.contains(key(item))),
    ...ring.where((item) => seen.contains(key(item))),
  ].take(count).toList();
  for (final item in chosen) {
    unawaited(history.record(key(item)));
  }
  return chosen;
}

/// Sets for a stage: the player's age, harder ones in later castles, and a
/// different slice each castle. [whole]: all of them, from that slice on.
List<T> pickForStage<T>(
  List<T> all,
  JourneyStage stage,
  int count,
  int Function(T) level, {
  bool whole = false,
}) {
  // The whole first kingdom plays easy sets only (owner's choice).
  final maxLevel = stage.kingdom == 0 && !stage.daily
      ? 1
      : switch (stage.cycle) {
          0 => 1,
          1 => 2,
          _ => 3,
        };
  var pool = all.where((item) => level(item) <= maxLevel).toList();
  if (pool.length < count) pool = List.of(all);
  final start =
      (stage.seed ?? stage.section * count) % max(1, pool.length).toInt();
  return [
    for (
      var i = 0;
      i < (whole ? pool.length : min<int>(count, pool.length));
      i++
    )
      pool[(start + i) % pool.length],
  ];
}

/// "ترتيب الأحداث": three sets of four cards; tap them in order to number
/// them (tap a numbered card to take its number back), then check.
class OrderingScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own sets.
  final List<OrderingSet>? sets;
  const OrderingScreen({super.key, required this.stage, this.sets});

  @override
  State<OrderingScreen> createState() => _OrderingScreenState();
}

class _OrderingScreenState extends State<OrderingScreen> {
  static const count = 3;

  /// Hints a set allows: each puts the next card in its right place.
  static const hintsPerSet = 2;
  late final _random = widget.stage.random;
  List<OrderingSet>? _sets;
  int _index = 0, _solved = 0;

  /// Hints used in the whole stage and in this set; the cards they placed.
  int _hints = 0, _setHints = 0;

  /// Orders checked wrong so far (the cards shake).
  int _wrongSets = 0;
  final Set<int> _locked = {};

  /// The cards as shown (item numbers), and the items in the order tapped.
  late List<int> _order;
  final List<int> _picks = [];
  bool? _right;
  bool _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 500), () {
    if (mounted) setState(() => _reveal = true);
  });

  /// Seconds for each set: roomy (a minute for children, 45 seconds for
  /// adults); at zero the set is checked as it stands.
  late final int setSeconds = widget.stage.age == WarriorAge.child ? 60 : 45;
  int _left = 0;
  Timer? _clock;
  bool _paused = false;

  /// The explanation of the game; the clock waits while it is open.
  Future<void> _help({bool force = false}) async {
    _paused = true;
    await GameIntro.show(context, StageKind.ordering, force: force);
    _paused = false;
  }

  void _startClock() {
    _clock?.cancel();
    _left = setSeconds;
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _done || _right != null || _paused) return;
      setState(() => _left--);
      if (_left <= 0) _check(timeUp: true);
    });
  }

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
    var all = widget.sets;
    if (all == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/ordering.json'),
      ) as List;
      all = [
        for (final item in data)
          OrderingSet.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    }
    final mine = spreadTopics(
      all.where((set) => set.fits(widget.stage.age)).toList(),
    );
    final sets = await pickFreshForStage(
      mine,
      widget.stage,
      count,
      (s) => s.level,
      (s) => s.id,
    );
    if (!mounted) return;
    setState(() => _sets = sets);
    _shuffle();
    _clock?.cancel();
    await _help();
    if (mounted) _startClock();
  }

  void _shuffle() {
    final n = _sets![_index].items.length;
    do {
      _order = List.generate(n, (i) => i)..shuffle(_random);
    } while (List.generate(n, (i) => i).join() == _order.join());
    _picks.clear();
    _locked.clear();
    _setHints = 0;
    _right = null;
    _startClock();
  }

  /// Puts the next card in its right place: the cards already numbered
  /// right from the first stay, the rest are cleared.
  Future<void> _hint() async {
    if (_done || _right != null || _setHints >= hintsPerSet) return;
    // The clock waits while the player chooses how to pay.
    _paused = true;
    final free = await HelperChoice.ask(context, 'كل تلميحين ينقصان نجمة');
    _paused = false;
    if (free == null || !mounted) return;
    if (_done || _right != null || _setHints >= hintsPerSet) return;
    var good = 0;
    while (good < _picks.length && _picks[good] == good) {
      good++;
    }
    if (good >= _order.length) return;
    unawaited(GameAudio.effect('reveal'));
    setState(() {
      if (!free) _hints++;
      _setHints++;
      _picks
        ..removeRange(good, _picks.length)
        ..add(good);
      _locked.addAll(_picks);
    });
  }

  void _tap(int item) {
    if (_done || _right != null || _locked.contains(item)) return;
    unawaited(GameAudio.effect('card_place'));
    setState(() {
      if (!_picks.remove(item)) _picks.add(item);
    });
  }

  void _check({bool timeUp = false}) {
    if (_right != null) return;
    if (!timeUp && _picks.length < _order.length) return;
    _clock?.cancel();
    final right =
        _picks.length == _order.length &&
        List.generate(_picks.length, (i) => i).join() == _picks.join();
    if (timeUp) unawaited(GameAudio.effect('time_up'));
    setState(() {
      _right = right;
      if (right) {
        _solved++;
      } else {
        _wrongSets++;
      }
    });
    unawaited(GameAudio.effect(right ? 'correct' : 'wrong'));
    Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      setState(() {
        if (_index + 1 < _sets!.length) {
          _index++;
          _shuffle();
        } else {
          _done = true;
          _revealSoon();
          unawaited(JourneyProgress.record(widget.stage, _stars));
        }
      });
    });
  }

  /// A star for each set in the right order; every two hints cost one (a
  /// solved stage keeps at least one).
  int get _stars => _solved == 0 ? 0 : max(1, min(3, _solved) - _hints ~/ 2);

  /// Tests: puts the cards in the right order.
  @visibleForTesting
  void solveForTest() => setState(
    () => _picks
      ..clear()
      ..addAll(List.generate(_order.length, (i) => i)),
  );

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('⏳ المرحلة ${widget.stage.number}: ترتيب الأحداث'),
        actions: [
          IconButton(
            key: const ValueKey('ordering-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () => _help(force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_ordering.jpg',
        child: SafeArea(
          child: sets == null
              ? const Center(child: CircularProgressIndicator())
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint: _solved == 0
                          ? 'لم يُرتَّب أي ترتيب صحيحًا. حاول مجددًا!'
                          : 'رتّبت $_solved من ${sets.length} صحيحًا'
                                '${_hints == 0 ? '' : '، واستعملت $_hints تلميحات'}.',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _setView(sets[_index]),
        ),
      ),
    );
  }

  Widget _setView(OrderingSet set) {
    final checked = _right != null;
    final ready = _picks.length == _order.length;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            '${_index + 1} / ${_sets!.length}',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 6),
          // The task in a framed box, and the time left under it.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xD910192E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: raceGold, width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 8),
              ],
            ),
            child: Text(
              set.prompt,
              key: const ValueKey('ordering-prompt'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: raceGold,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '⏱️ $_left',
                key: const ValueKey('ordering-clock'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _left <= 10 ? Colors.redAccent : Colors.white,
                  shadows: const [Shadow(blurRadius: 6)],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _left / setSeconds,
                    minHeight: 6,
                    color: _left <= 10 ? Colors.redAccent : raceGold,
                    backgroundColor: Colors.white24,
                  ),
                ),
              ),
            ],
          ),
          const Text(
            'اضغط على البطاقات بالترتيب: الأول ثم الثاني… واضغط مرة أخرى لإلغاء الرقم',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
              shadows: [Shadow(blurRadius: 6)],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Nudge(
              shakes: _wrongSets,
              hops: _solved,
              child: ListView(
                children: [
                  for (final item in _order) _card(set, item, checked),
                ],
              ),
            ),
          ),
          if (checked)
            Text(
              _right!
                  ? 'ترتيب صحيح! ✅'
                  : 'الترتيب الصحيح ظاهر بجانب كل بطاقة ❌',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                color: _right! ? Colors.greenAccent : Colors.redAccent,
                shadows: const [Shadow(blurRadius: 6)],
              ),
            )
          else ...[
            OutlinedButton(
              key: const ValueKey('ordering-hint'),
              onPressed: _setHints < hintsPerSet ? _hint : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: raceGold,
                side: const BorderSide(color: raceGold),
              ),
              child: Text(
                '💡 ضع البطاقة التالية مكانها (${hintsPerSet - _setHints})',
              ),
            ),
            const Text(
              'كل تلميحين ينقصان نجمة',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              key: const ValueKey('ordering-check'),
              onPressed: ready ? _check : null,
              style: FilledButton.styleFrom(
                backgroundColor: raceGold,
                foregroundColor: const Color(0xFF21170D),
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.check),
              label: const Text('تحقّق', style: TextStyle(fontSize: 20)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card(OrderingSet set, int item, bool checked) {
    final (text, note) = set.items[item];
    final pick = _picks.indexOf(item);
    final rightPlace = pick == item;
    return Card(
      key: ValueKey('ordering-$item'),
      color: !checked
          ? (pick < 0 ? const Color(0xFF2E3B57) : const Color(0xFF4A3A1C))
          : rightPlace
          ? Colors.green.shade700
          : Colors.red.shade700,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: _locked.contains(item)
              ? Colors.lightGreenAccent
              : pick < 0
              ? Colors.white24
              : raceGold,
          width: 2,
        ),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () => _tap(item),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: pick < 0 ? Colors.white12 : raceGold,
          child: Text(
            pick < 0 ? '' : '${pick + 1}',
            style: const TextStyle(
              color: Color(0xFF21170D),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          text,
          style: const TextStyle(fontSize: 19, color: Colors.white),
        ),
        subtitle: checked && note != null
            ? Text(note, style: const TextStyle(color: Colors.white70))
            : null,
        trailing: checked && !rightPlace
            ? Text(
                'الصحيح: ${item + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              )
            : null,
      ),
    );
  }
}
