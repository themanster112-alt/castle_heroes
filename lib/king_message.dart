import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'crossword.dart';
import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'ordering_game.dart' show pickFreshForStage;
import 'race_game.dart';

/// One king's message: letters on a circle and the words they make.
class KingMessage {
  final String id, age;
  final List<String> letters, words, extra;
  const KingMessage(this.id, this.age, this.letters, this.words, this.extra);

  factory KingMessage.fromJson(Map<String, dynamic> json) => KingMessage(
    json['id'] as String,
    json['age'] as String,
    List<String>.from(json['letters'] as List),
    List<String>.from(json['words'] as List),
    List<String>.from(json['extra'] as List? ?? const []),
  );

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');

  /// Messages of three letters only up to this stage (owner's choice).
  static const shortStages = 100;

  /// Bigger messages for later castles.
  int get level => letters.length <= 3
      ? 1
      : letters.length == 4
      ? 2
      : 3;
}

/// "رسالة الملك": swipe (or tap) the letters on the circle to write the
/// hidden words, laid out as a small crossword: a found word shows its
/// letters, and the ones it shares help with the words crossing it. A hint
/// shows a letter of a missing word and costs a star.
class KingMessageScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own message.
  final KingMessage? message;
  const KingMessageScreen({super.key, required this.stage, this.message});

  @override
  State<KingMessageScreen> createState() => _KingMessageScreenState();
}

class _KingMessageScreenState extends State<KingMessageScreen> {
  KingMessage? _message;
  late List<String> _wheel;
  final List<int> _path = [];
  final Set<String> _found = {}, _bonus = {};
  final Map<String, int> _shown = {};

  /// The words on the crossword, and the word that lit up last.
  List<Placement> _layout = const [];
  String? _lit;

  /// Letters flying from the wheel to their boxes, and the boxes waiting
  /// for them (they open when the letter lands).
  final _boardKey = GlobalKey(),
      _wheelKey = GlobalKey(),
      _gridKey = GlobalKey();
  List<_Flight> _flights = const [];
  final Set<(int, int)> _incoming = {};
  int _gridCols = 1;
  double _gridSize = 40;
  static const _flyMs = 420, _flyGap = 90;

  /// Sends the letters of [word] (taken at wheel spots [from]) to its boxes.
  void _fly(String word, List<int> from) {
    if (reduceMotion(context)) return;
    final board = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    final wheel = _wheelKey.currentContext?.findRenderObject() as RenderBox?;
    final grid = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    final place = _layout.where((p) => p.word == word).firstOrNull;
    if (board == null || wheel == null || grid == null || place == null) return;
    if (from.length != word.length) return;
    final flights = <_Flight>[];
    for (var i = 0; i < word.length; i++) {
      final (r, c) = place.cell(i);
      final start = board.globalToLocal(wheel.localToGlobal(_centres[from[i]]));
      final end = board.globalToLocal(
        grid.localToGlobal(
          Offset(
            (_gridCols - 1 - c) * _gridSize + _gridSize / 2,
            r * _gridSize + _gridSize / 2,
          ),
        ),
      );
      flights.add(_Flight(word[i], start, end, i * _flyGap, _gridSize));
    }
    _flights = flights;
    _incoming.addAll(place.cells);
    Timer(Duration(milliseconds: _flyMs + _flyGap * word.length), () {
      if (!mounted) return;
      setState(() {
        _flights = const [];
        _incoming.clear();
      });
    });
  }

  int _hints = 0;
  String? _flash;
  bool _done = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 1500), () {
    if (mounted) setState(() => _reveal = true);
  });

  /// Letter centres on the wheel, for swiping.
  final List<Offset> _centres = [];
  static const _letterRadius = 30.0;

  /// Letters taken by the finger now on the wheel.
  int _taken = 0;

  /// Words tried that are not in the message (the word shakes).
  int _misses = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var message = widget.message;
    if (message == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/messages.json'),
      ) as List;
      final all = [
        for (final item in data)
          KingMessage.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      final mine = all.where((m) => m.fits(widget.stage.age)).toList();
      // The first 100 stages: three-letter messages only, for every age
      // (owner's choice).
      final short = all.where((m) => m.letters.length == 3).toList();
      // Short words make a tiny crossword: messages with a word of four
      // letters or more first, then any of four letters or more, while
      // there are enough of them.
      final rich = mine
          .where((m) => m.words.any((w) => w.length >= 4))
          .toList();
      final longer = mine.where((m) => m.letters.length >= 4).toList();
      message = (await pickFreshForStage(
        !widget.stage.daily &&
                widget.stage.number <= KingMessage.shortStages &&
                short.isNotEmpty
            ? short
            : rich.length >= 8
            ? rich
            : longer.length >= 10
            ? longer
            : mine,
        widget.stage,
        1,
        // Up to five letters count as easy: the crossword needs them from
        // the first kingdom on (three make tiny grids).
        (m) => m.letters.length <= 5 ? 1 : 2,
        (m) => m.id,
      )).first;
    }
    if (!mounted) return;
    unawaited(GameAudio.effect('scroll'));
    final layout = crosswordLayout(message.words);
    setState(() {
      _layout = layout;
      _message = message;
      _wheel = List.of(message!.letters)..shuffle(widget.stage.random);
    });
    if (mounted) await GameIntro.show(context, StageKind.message);
  }

  String get _word => _path.map((i) => _wheel[i]).join();

  /// Takes the letter under the finger (a little beyond its circle counts).
  void _touch(Offset at) {
    for (var i = 0; i < _centres.length; i++) {
      if ((_centres[i] - at).distance <= _letterRadius + 8 &&
          !_path.contains(i)) {
        _taken++;
        setState(() => _path.add(i));
        unawaited(GameAudio.effect('letter', volume: .6));
        return;
      }
    }
  }

  void _submit() {
    final message = _message!;
    final word = _word;
    final from = [..._path];
    setState(() {
      _path.clear();
      if (message.words.contains(word) && !_found.contains(word)) {
        _found.add(word);
        _fly(word, from);
        _lit = word;
        Timer(const Duration(milliseconds: 900), () {
          if (mounted && _lit == word) setState(() => _lit = null);
        });
        unawaited(GameAudio.effect('correct'));
        _flash = '✅ $word';
      } else if (message.extra.contains(word) && !_bonus.contains(word)) {
        _bonus.add(word);
        _flash = '🎁 كلمة إضافية: $word';
      } else if (word.length > 1) {
        _flash = _found.contains(word)
            ? 'وجدتها من قبل'
            : 'ليست من كلمات الرسالة';
        _misses++;
      }
      if (_found.length == message.words.length) _finish();
    });
  }

  Future<void> _hint() async {
    final free = await HelperChoice.ask(context, 'التلميح ينقص نجمة');
    if (free == null || !mounted) return;
    final missing = _message!.words.where((w) => !_found.contains(w));
    if (missing.isEmpty) return;
    final open = _openCells();
    for (final word in missing) {
      final place = _layout.firstWhere((p) => p.word == word);
      var shown = _shown[word] ?? 0;
      while (shown < word.length && open.contains(place.cell(shown))) {
        shown++;
      }
      if (shown >= word.length) continue;
      setState(() {
        if (!free) _hints++;
        _shown[word] = shown + 1;
      });
      return;
    }
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _revealSoon();
    unawaited(JourneyProgress.record(widget.stage, _stars));
  }

  /// All words: 3 stars minus hints (at least 1); giving up keeps a star per
  /// third found.
  int get _stars {
    final message = _message!;
    final share = _found.length / message.words.length;
    if (share >= 1) return max(1, 3 - _hints);
    return min(
      share >= 2 / 3
          ? 2
          : share >= 1 / 3
          ? 1
          : 0,
      max(0, 3 - _hints),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    return Scaffold(
      backgroundColor: const Color(0xFF2A1B10),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('📜 المرحلة ${widget.stage.number}: رسالة الملك'),
        actions: [
          IconButton(
            key: const ValueKey('message-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () =>
                GameIntro.show(context, StageKind.message, force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_message.jpg',
        shade: 0.4,
        child: SafeArea(
          child: message == null
              ? const Center(child: CircularProgressIndicator())
              : _reveal
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint:
                          'وجدت ${_found.length} من ${message.words.length} كلمات'
                          '${_bonus.isEmpty ? '' : ' و${_bonus.length} إضافية'}'
                          '${_hints == 0 ? '' : '، واستعملت $_hints تلميحات'}.',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pop(context, 'retry'),
                    ),
                  ),
                )
              : _board(message),
        ),
      ),
    );
  }

  Widget _board(KingMessage message) => Stack(
    key: _boardKey,
    children: [
      _boardColumn(message),
      for (final flight in _flights)
        _FlyingLetter(
          key: ValueKey('fly-${flight.letter}-${flight.delay}-${flight.end}'),
          flight: flight,
          duration: _flyMs,
        ),
    ],
  );

  Widget _boardColumn(KingMessage message) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        const Text(
          'فكّ رسالة الملك: كوّن الكلمات المخفية من الحروف',
          textAlign: TextAlign.center,
          style: TextStyle(color: raceGold, fontSize: 18),
        ),
        const SizedBox(height: 10),
        _crossword(),
        const SizedBox(height: 8),
        SizedBox(
          height: 28,
          child: Nudge(
            shakes: _misses,
            hops: _found.length,
            child: Text(
              _flash ?? '',
              key: const ValueKey('message-flash'),
              style: const TextStyle(color: Colors.white, fontSize: 17),
            ),
          ),
        ),
        Nudge(
          child: Text(
            _word.isEmpty ? ' ' : _word,
            key: const ValueKey('message-word'),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        Expanded(child: Center(child: _wheelView())),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('message-hint'),
                onPressed: _hint,
                style: OutlinedButton.styleFrom(foregroundColor: raceGold),
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('تلميح (−⭐)'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('message-give-up'),
                onPressed: () => setState(_finish),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                ),
                icon: const Icon(Icons.flag_outlined),
                label: const Text('أنهِ المرحلة'),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  /// The cells showing their letter: those of found words and hinted ones.
  Set<(int, int)> _openCells() => {
    for (final p in _layout)
      if (_found.contains(p.word))
        ...p.cells
      else
        for (var i = 0; i < (_shown[p.word] ?? 0); i++) p.cell(i),
  }..removeAll(_incoming);

  /// The crossword, read right to left: an empty box for a hidden letter.
  Widget _crossword() {
    final cells = <(int, int), String>{
      for (final p in _layout)
        for (var i = 0; i < p.letters.length; i++) p.cell(i): p.letters[i],
    };
    if (cells.isEmpty) return const SizedBox.shrink();
    final rows = cells.keys.map((c) => c.$1).reduce(max) + 1;
    final cols = cells.keys.map((c) => c.$2).reduce(max) + 1;
    final open = _openCells();
    final lit = {
      for (final p in _layout)
        if (p.word == _lit) ...p.cells,
    };
    return LayoutBuilder(
      builder: (context, box) {
        final height = MediaQuery.sizeOf(context).height * .34;
        final size = min(
          cols <= 3 && rows <= 3 ? 84.0 : 58.0,
          min((box.maxWidth - 8) / cols, height / rows),
        );
        _gridCols = cols;
        _gridSize = size;
        return SizedBox(
          key: _gridKey,
          child: SizedBox(
            key: const ValueKey('message-crossword'),
            width: cols * size,
            height: rows * size,
            child: Stack(
              children: [
                for (final MapEntry(key: (r, c), value: letter)
                    in cells.entries)
                  Positioned(
                    // Columns run right to left, as Arabic is read.
                    left: (cols - 1 - c) * size,
                    top: r * size,
                    width: size,
                    height: size,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: lit.contains((r, c))
                            ? const Color(0xFF6FBF5E)
                            : open.contains((r, c))
                            ? const Color(0xFFFFF6DE)
                            : const Color(0xB32A1B10),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: raceGold, width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: open.contains((r, c))
                          ? FittedBox(
                              child: Text(
                                letter,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF3B2410),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _wheelView() => LayoutBuilder(
    builder: (context, box) {
      final size = min(min(box.maxWidth, box.maxHeight), 300.0);
      final centre = Offset(size / 2, size / 2);
      final radius = size / 2 - _letterRadius - 6;
      _centres
        ..clear()
        ..addAll([
          for (var i = 0; i < _wheel.length; i++)
            centre +
                Offset(
                  radius * cos(-pi / 2 + 2 * pi * i / _wheel.length),
                  radius * sin(-pi / 2 + 2 * pi * i / _wheel.length),
                ),
        ]);
      return SizedBox(
        key: _wheelKey,
        width: size,
        height: size,
        // Raw touches: the first letter counts the moment the finger lands
        // (a drag gesture would only start after the finger has moved).
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_done) return;
            _taken = 0;
            _touch(e.localPosition);
          },
          onPointerMove: (e) {
            if (!_done) _touch(e.localPosition);
          },
          onPointerUp: (_) {
            if (_done) return;
            // A swipe over letters sends the word; a tap on a letter adds it,
            // and a tap away from the letters sends what was tapped.
            if (_taken >= 2 || _taken == 0 && _path.isNotEmpty) _submit();
          },
          child: CustomPaint(
            painter: _WheelLines([for (final i in _path) _centres[i]]),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x33E9BD66),
                      border: Border.all(color: raceGold, width: 2),
                    ),
                  ),
                ),
                for (var i = 0; i < _wheel.length; i++)
                  Positioned(
                    left: _centres[i].dx - _letterRadius,
                    top: _centres[i].dy - _letterRadius,
                    child: Container(
                      key: ValueKey('message-letter-$i'),
                      width: _letterRadius * 2,
                      height: _letterRadius * 2,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _path.contains(i)
                            ? raceGold
                            : const Color(0xFFFFF6DE),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 6),
                        ],
                      ),
                      child: Text(
                        _wheel[i],
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF4A2A08),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// Tests: the letters in wheel order.
  @visibleForTesting
  List<String> get wheelForTest => _wheel;

  /// Tests: writes a word by tapping its letters, then submits it.
  @visibleForTesting
  void writeForTest(String word) {
    for (final ch in word.split('')) {
      final i = [
        for (var k = 0; k < _wheel.length; k++)
          if (_wheel[k] == ch && !_path.contains(k)) k,
      ].first;
      _path.add(i);
    }
    _submit();
  }
}

class _WheelLines extends CustomPainter {
  final List<Offset> points;
  _WheelLines(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final paint = Paint()
      ..color = const Color(0xCCE9BD66)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < points.length; i++) {
      canvas.drawLine(points[i - 1], points[i], paint);
    }
  }

  @override
  bool shouldRepaint(_WheelLines old) => old.points != points;
}

/// One letter flying from the wheel to its box.
class _Flight {
  final String letter;
  final Offset start, end;
  final int delay;
  final double size;
  const _Flight(this.letter, this.start, this.end, this.delay, this.size);
}

class _FlyingLetter extends StatefulWidget {
  final _Flight flight;
  final int duration;
  const _FlyingLetter({
    super.key,
    required this.flight,
    required this.duration,
  });

  @override
  State<_FlyingLetter> createState() => _FlyingLetterState();
}

class _FlyingLetterState extends State<_FlyingLetter>
    with SingleTickerProviderStateMixin {
  late final _go = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.duration),
  );
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _wait = Timer(Duration(milliseconds: widget.flight.delay), () {
      if (mounted) _go.forward();
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _go.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _go,
    builder: (context, _) {
      final t = Curves.easeInOutCubic.transform(_go.value);
      final f = widget.flight;
      // An arc up and over to the box, shrinking from the wheel's size.
      final at = Offset.lerp(f.start, f.end, t)! + Offset(0, -sin(t * pi) * 60);
      final size = 52 + (f.size - 4 - 52) * t;
      return Positioned(
        left: at.dx - size / 2,
        top: at.dy - size / 2,
        width: size,
        height: size,
        child: IgnorePointer(
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6DE),
              borderRadius: BorderRadius.circular(8 + (1 - t) * 18),
              border: Border.all(color: raceGold, width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 6),
              ],
            ),
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  f.letter,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3B2410),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
