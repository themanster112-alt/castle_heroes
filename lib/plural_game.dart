import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_intro.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'ordering_game.dart' show pickForStage;
import 'race_game.dart';

/// Words for a word game stage, easy first and harder as the journey goes on:
/// each section takes the next slice of the list (sorted by level), counted
/// from the section where the game first appears. The daily challenge picks
/// by its seed, the same for everyone.
List<T> pickWordsForStage<T>(
  List<T> all,
  JourneyStage stage,
  int count,
  int Function(T) level, {
  required int firstSection,
}) {
  if (stage.daily) return pickForStage(all, stage, count, level);
  var pool = [...all]..sort((a, b) => level(a).compareTo(level(b)));
  if (pool.isEmpty) return const [];
  // Harder words as the journey goes on, and from the start for adults: the
  // easy ones are guessed at once. (Owner: adults found it too easy.)
  final step = max(0, stage.section - firstSection);
  final adult = stage.age == WarriorAge.adult;
  final wanted = step < (adult ? 0 : 6)
      ? 1
      : step < (adult ? 8 : 16)
      ? 2
      : 3;
  final harder = pool.where((item) => level(item) >= wanted).toList();
  if (harder.length >= count * 4) pool = harder;
  final start = (step * count) % pool.length;
  return [
    for (var i = 0; i < min(count, pool.length); i++)
      pool[(start + i + pool.length * 4) % pool.length],
  ];
}

/// One word: its singular, the plural to build and other valid plurals.
class PluralWord {
  final String id, age, singular, plural;
  final int level;
  final List<String> alt;

  /// True when [plural] is the diminutive of [singular] ("جبل" → "جبيل").
  final bool small;
  const PluralWord(
    this.id,
    this.age,
    this.level,
    this.singular,
    this.plural,
    this.alt, {
    this.small = false,
  });

  factory PluralWord.fromJson(
    Map<String, dynamic> json, {
    bool small = false,
  }) => PluralWord(
    json['id'] as String,
    json['age'] as String,
    json['level'] as int,
    json['singular'] as String,
    json['plural'] as String,
    List<String>.from(json['alt'] as List? ?? const []),
    small: small,
  );

  /// What the player is asked to build.
  String get kind => small ? 'تصغير' : 'جمع';

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');

  /// Every plural the game accepts.
  List<String> get accepted => [plural, ...alt];
}

/// The letters the player gets: those of every accepted plural (a letter as
/// many times as the most that any of them uses it) and [decoys] extra ones
/// that are not in any of them, shuffled.
List<String> pluralTiles(PluralWord word, int decoys, Random random) {
  final need = <String, int>{};
  for (final form in word.accepted) {
    final count = <String, int>{};
    for (final letter in form.split('')) {
      count[letter] = (count[letter] ?? 0) + 1;
    }
    count.forEach((letter, n) {
      if (n > (need[letter] ?? 0)) need[letter] = n;
    });
  }
  final tiles = <String>[
    for (final e in need.entries) ...List.filled(e.value, e.key),
  ];
  const pool = 'ابتثجحخدذرزسشصضطظعغفقكلمنهويأإ';
  final spare = pool.split('').where((l) => !need.containsKey(l)).toList()
    ..shuffle(random);
  tiles.addAll(spare.take(decoys));
  return tiles..shuffle(random);
}

/// Letters of decoys by level: 2, 4, 6.
int pluralDecoys(int level) => switch (level) {
  1 => 2,
  2 => 4,
  _ => 6,
};

/// "ركّب الجمع": a singular word, and the letters of its plural scattered
/// among a few that do not belong. The answer is never shown. Three wrong
/// checks end a word.
class PluralScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own words (and diminutives).
  final List<PluralWord>? words, smalls;
  const PluralScreen({super.key, required this.stage, this.words, this.smalls});

  @override
  State<PluralScreen> createState() => _PluralScreenState();
}

class _PluralScreenState extends State<PluralScreen> {
  static const count = 3, triesPerWord = 3;
  late final _random = widget.stage.random;
  List<PluralWord>? _words;
  int _index = 0, _points = 0, _right = 0;

  late List<String> _tiles;

  /// Tile numbers in the order the player took them.
  final List<int> _placed = [];
  int _wrongTries = 0, _shakes = 0, _hops = 0;
  bool _hinted = false;

  /// null while playing; true when built, false when the tries ran out.
  bool? _result;
  bool _done = false;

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
    for (final entry in _entries) {
      entry.remove();
    }
    super.dispose();
  }

  Future<void> _load() async {
    var all = widget.words;
    if (all == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/plurals.json'),
      ) as List;
      all = [
        for (final item in data)
          PluralWord.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    }
    var smalls = widget.smalls;
    if (smalls == null && widget.words == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/diminutives.json'),
      ) as List;
      smalls = [
        for (final item in data)
          PluralWord.fromJson(
            Map<String, dynamic>.from(item as Map),
            small: true,
          ),
      ];
    }
    List<PluralWord> pick(List<PluralWord> list) => [
      ...pickWordsForStage(
        list.where((w) => w.fits(widget.stage.age)).toList(),
        widget.stage,
        count,
        (w) => w.level,
        firstSection: 3,
      ),
    ]..shuffle(_random);
    final plurals = pick(all);
    // A word is asked once in a stage: not as a plural and as a diminutive.
    final taken = plurals.map((w) => w.singular).toSet();
    final little = pick([
      for (final w in smalls ?? const <PluralWord>[])
        if (!taken.contains(w.singular)) w,
    ]);
    // Turn by turn: a plural, a diminutive, a plural...
    final words = [
      for (var i = 0; i < max(plurals.length, little.length); i++) ...[
        if (i < plurals.length) plurals[i],
        if (i < little.length) little[i],
      ],
    ];
    if (!mounted) return;
    setState(() => _words = words);
    if (words.isNotEmpty) _deal();
    if (words.isNotEmpty && mounted) {
      await GameIntro.show(context, StageKind.plurals);
    }
  }

  PluralWord get _word => _words![_index];

  void _deal() {
    _tiles = pluralTiles(_word, pluralDecoys(_word.level), _random);
    _placed.clear();
    _flying.clear();
    _wrongTries = 0;
    _hinted = false;
    _result = null;
  }

  String get _built => _placed.map((i) => _tiles[i]).join();

  /// The tiles and the slots, to fly a letter from one to the other.
  final Map<int, GlobalKey> _tileKeys = {}, _slotKeys = {};

  /// Tiles whose letter is still in the air (its slot shows nothing yet).
  final Set<int> _flying = {};
  final List<OverlayEntry> _entries = [];

  GlobalKey _keyOf(Map<int, GlobalKey> keys, int i) =>
      keys.putIfAbsent(i, GlobalKey.new);

  Rect? _rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _take(int tile) {
    if (_result != null || _placed.contains(tile)) return;
    unawaited(GameAudio.effect('letter', volume: .6));
    final from = reduceMotion(context) ? null : _rectOf(_tileKeys[tile]);
    setState(() {
      _placed.add(tile);
      if (from != null) _flying.add(tile);
    });
    if (from == null) return;
    final slot = _placed.length - 1;
    // After the frame, the slot has its place on the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final to = _rectOf(_slotKeys[slot]);
      if (!mounted || to == null) {
        if (mounted) setState(() => _flying.remove(tile));
        return;
      }
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => FlyingLetter(
          letter: _tiles[tile],
          from: from,
          to: to,
          onDone: () {
            entry.remove();
            _entries.remove(entry);
            if (mounted) setState(() => _flying.remove(tile));
          },
        ),
      );
      _entries.add(entry);
      Overlay.of(context).insert(entry);
    });
  }

  void _back() {
    if (_result != null || _placed.isEmpty) return;
    setState(() => _flying.remove(_placed.removeLast()));
  }

  void _clear() {
    if (_result != null || _placed.isEmpty) return;
    setState(() {
      _placed.clear();
      _flying.clear();
    });
  }

  /// Puts the next right letter of the plural (once a word; the word then
  /// gives one point at most).
  void _hint() {
    if (_result != null || _hinted) return;
    final target = _word.plural;
    var good = 0;
    while (good < _placed.length &&
        good < target.length &&
        _tiles[_placed[good]] == target[good]) {
      good++;
    }
    if (good >= target.length) return;
    final spare = [
      for (var i = 0; i < _tiles.length; i++)
        if (!_placed.take(good).contains(i) && _tiles[i] == target[good]) i,
    ];
    if (spare.isEmpty) return;
    unawaited(GameAudio.effect('reveal'));
    setState(() {
      _hinted = true;
      _placed
        ..removeRange(good, _placed.length)
        ..add(spare.first);
    });
  }

  void _check() {
    if (_result != null || _placed.isEmpty) return;
    final built = _built;
    setState(() {
      if (_word.accepted.contains(built)) {
        unawaited(GameAudio.effect('correct'));
        _result = true;
        _right++;
        _hops++;
        _points += (_wrongTries == 0 && !_hinted) ? 2 : 1;
      } else {
        unawaited(GameAudio.effect('wrong'));
        _wrongTries++;
        _shakes++;
        if (_wrongTries >= triesPerWord) {
          _result = false;
        } else {
          _placed.clear();
        }
      }
    });
  }

  void _next() {
    if (_done) return;
    setState(() {
      if (_index + 1 < _words!.length) {
        _index++;
        _deal();
      } else {
        _done = true;
        _revealSoon();
        unawaited(JourneyProgress.record(widget.stage, _stars));
      }
    });
  }

  /// Two points for a word built at the first check without a hint, one for
  /// a later one. 90%: 3 stars; 60%: 2; 30%: 1.
  int get _stars {
    final most = (_words?.length ?? count) * 2;
    return _points >= most * .9
        ? 3
        : _points >= most * .6
        ? 2
        : _points >= most * .3
        ? 1
        : 0;
  }

  @override
  Widget build(BuildContext context) {
    final words = _words;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text(
          widget.stage.daily
              ? '🧱 جمع وتصغير'
              : '🧱 المرحلة ${widget.stage.number}: جمع وتصغير',
        ),
        actions: [
          IconButton(
            key: const ValueKey('plural-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.plurals, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_plural.jpg',
        child: SafeArea(
          child: words == null
              ? const Center(child: CircularProgressIndicator())
              : words.isEmpty
              ? const Center(child: Text('لا توجد كلمات الآن.'))
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'ركّبت $_right من ${words.length} كلمات.'
                          '${_stars == 3 ? ' لغوي ماهر! 🧱' : ' ركّب الكلمة من أول محاولة وبدون تلميح لتأخذ نجومًا أكثر.'}',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _round(words[_index]),
        ),
      ),
    );
  }

  Widget _round(PluralWord word) {
    const shadow = [Shadow(blurRadius: 8)];
    final playing = _result == null;
    final boxes = max(word.plural.length, _placed.length);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الكلمة ${_index + 1} من ${_words!.length}'
              ' • المحاولات الباقية: ${triesPerWord - _wrongTries}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: raceGold,
                fontSize: 16,
                shadows: shadow,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xD910192E),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: raceGold),
              ),
              child: Column(
                children: [
                  Text(
                    word.small ? 'ما تصغير الكلمة؟' : 'ما جمع الكلمة؟',
                    key: const ValueKey('plural-ask'),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  Text(
                    word.singular,
                    key: const ValueKey('plural-singular'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Nudge(
              shakes: _shakes,
              hops: _hops,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < boxes; i++)
                    _box(
                      i < _placed.length && !_flying.contains(_placed[i])
                          ? _tiles[_placed[i]]
                          : '',
                      key: ValueKey('plural-slot-$i'),
                      anchor: _keyOf(_slotKeys, i),
                      color: _result == true
                          ? const Color(0xFF2E7D4F)
                          : _result == false
                          ? const Color(0xFF8E3030)
                          : const Color(0xFF14100B),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: Center(
                child: Text(
                  _result == true
                      ? '✅ أحسنت! ${word.plural}'
                      : _result == false
                      ? '🔒 ال${word.kind} هو: ${word.plural}'
                      : _wrongTries > 0
                      ? 'ليس هذا الجمع. جرّب مرة أخرى'
                      : 'اضغط الحروف بالترتيب لتركّب ال${word.kind}',
                  key: const ValueKey('plural-clue'),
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
            if (_result == true && word.alt.isNotEmpty)
              Text(
                'ويصح أيضًا: ${word.alt.join('، ')}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, shadows: shadow),
              ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _tiles.length; i++)
                  _tile(i, enabled: playing),
              ],
            ),
            const SizedBox(height: 16),
            if (playing) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('plural-hint'),
                      onPressed: _hinted ? null : _hint,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: raceGold,
                        side: const BorderSide(color: raceGold),
                        backgroundColor: const Color(0x9910192E),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Text('💡'),
                      label: const Text('حرف'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('plural-back'),
                    onPressed: _placed.isEmpty ? null : _back,
                    onLongPress: _clear,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF2E3B57),
                      foregroundColor: raceGold,
                      minimumSize: const Size(52, 48),
                    ),
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const ValueKey('plural-check'),
                onPressed: _placed.isEmpty ? null : _check,
                style: FilledButton.styleFrom(
                  backgroundColor: raceGold,
                  foregroundColor: const Color(0xFF21170D),
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.check),
                label: const Text('تحقّق', style: TextStyle(fontSize: 20)),
              ),
            ] else
              FilledButton(
                key: const ValueKey('plural-next'),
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
    );
  }

  Widget _box(
    String letter, {
    Key? key,
    GlobalKey? anchor,
    required Color color,
  }) => KeyedSubtree(
    key: anchor,
    child: Container(
      key: key,
      width: 46,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: raceGold, width: 2),
      ),
      child: Text(
        letter,
        style: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    ),
  );

  Widget _tile(int i, {required bool enabled}) {
    final used = _placed.contains(i);
    return KeyedSubtree(
      key: _keyOf(_tileKeys, i),
      child: GestureDetector(
        key: ValueKey('plural-tile-$i'),
        onTap: enabled ? () => _take(i) : null,
        child: Opacity(
          opacity: used ? .25 : 1,
          child: Container(
            width: 50,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE9D3A0),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF7A5524), width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black54, offset: Offset(0, 3)),
              ],
            ),
            child: Text(
              _tiles[i],
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: Color(0xFF3B2412),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tests: the letters shown, and taking the tiles of a word in order.
  @visibleForTesting
  List<String> get tilesForTest => List.of(_tiles);
  @visibleForTesting
  List<PluralWord> get wordsForTest => List.of(_words!);
  @visibleForTesting
  void skipForTest() => setState(() {
    _index++;
    _deal();
  });
  @visibleForTesting
  void typeForTest(String word) {
    _placed.clear();
    final taken = <int>{};
    for (final letter in word.split('')) {
      final tile = [
        for (var i = 0; i < _tiles.length; i++)
          if (!taken.contains(i) && _tiles[i] == letter) i,
      ].first;
      taken.add(tile);
      _placed.add(tile);
    }
    setState(() {});
  }
}
