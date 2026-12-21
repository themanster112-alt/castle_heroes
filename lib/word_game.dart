import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'arrow_puzzle.dart' show Cell;
import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart';
import 'word_search.dart';
import 'word_search_data.dart';

/// "تركيب الكلمات": a picture hints at five words hidden in a grid of
/// letters. Drag a finger over the letters in a straight line (any way, even
/// backwards) to write a word; it fills its blank above.
class WordGameScreen extends StatefulWidget {
  final JourneyStage stage;
  final Random? random;
  const WordGameScreen({super.key, required this.stage, this.random});

  /// Wrong lines and hints that still give three and two stars.
  static (int, int) limits(WarriorAge age) =>
      age == WarriorAge.child ? (3, 7) : (3, 6);

  static const colors = [
    Color(0xFF4FC3F7),
    Color(0xFFFFB74D),
    Color(0xFF81C784),
    Color(0xFFF06292),
    Color(0xFFBA68C8),
  ];

  @override
  State<WordGameScreen> createState() => _WordGameScreenState();
}

class _WordGameScreenState extends State<WordGameScreen> {
  late final Random _random = widget.random ?? widget.stage.random;
  late final WordTheme _theme = _pickTheme();
  late final WordGrid _grid = _makeGrid();

  /// Words found, in the order found, with the cells they cover.
  final _found = <String, List<Cell>>{};
  final _hinted = <String>{};
  List<Cell> _selection = const [];
  Cell? _anchor;
  int _wrong = 0, _hints = 0;
  bool _done = false, _reveal = false;

  bool get _child => widget.stage.age == WarriorAge.child;

  WordTheme _pickTheme() {
    final list = _child ? childWordThemes : adultWordThemes;
    return list[_random.nextInt(list.length)];
  }

  WordGrid _makeGrid() {
    // As small as the longest word allows, and few directions.
    return WordGrid.smallest(
      _theme.words,
      WordGrid.directionsFor(child: _child, cycle: widget.stage.cycle),
      _random,
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() async {
        if (mounted) await GameIntro.show(context, StageKind.words);
      }),
    );
  }

  int get _penalty => _wrong + _hints;

  int get _stars {
    final (three, two) = WordGameScreen.limits(widget.stage.age);
    return _penalty <= three
        ? 3
        : _penalty <= two
        ? 2
        : 1;
  }

  void _start(Offset at, double cell) {
    if (_done) return;
    final c = _cellAt(at, cell);
    if (c == null || _anchor == c) return;
    unawaited(GameAudio.effect('letter', volume: .5));
    setState(() {
      _anchor = c;
      _selection = [c];
    });
  }

  void _move(Offset at, double cell) {
    final anchor = _anchor;
    if (anchor == null || _done) return;
    final dx = at.dx / cell - (anchor.$2 + .5),
        dy = at.dy / cell - (anchor.$1 + .5);
    final next = _grid.selection(anchor, dx, dy);
    if (next.length != _selection.length || next.last != _selection.last) {
      setState(() => _selection = next);
    }
  }

  void _end() {
    final cells = _selection;
    setState(() {
      _anchor = null;
      _selection = const [];
    });
    if (cells.length < 2 || _done) return;
    final text = _grid.read(cells);
    // The line must be dragged from the word's first letter to its last.
    for (final word in _theme.words) {
      if (_found.containsKey(word)) continue;
      if (text == word) {
        setState(() => _found[word] = cells);
        unawaited(GameAudio.effect('match'));
        if (_found.length == _theme.words.length) {
          _done = true;
          unawaited(GameAudio.effect('win'));
          unawaited(JourneyProgress.record(widget.stage, _stars));
          Timer(const Duration(milliseconds: 900), () {
            if (mounted) setState(() => _reveal = true);
          });
        }
        return;
      }
    }
    // A line of letters that is none of the words.
    if (cells.length >= 3) {
      setState(() => _wrong++);
      unawaited(GameAudio.effect('wrong', volume: .5));
    }
  }

  Cell? _cellAt(Offset at, double cell) {
    final r = (at.dy / cell).floor(), c = (at.dx / cell).floor();
    if (r < 0 || c < 0 || r >= _grid.size || c >= _grid.size) return null;
    return (r, c);
  }

  /// A hint: the first letter of a word still hidden. It costs like a
  /// wrong line.
  Future<void> _hint() async {
    if (_done) return;
    final hidden = [
      for (final w in _theme.words)
        if (!_found.containsKey(w) && !_hinted.contains(w)) w,
    ];
    if (hidden.isEmpty) return;
    // Costs like a wrong line, unless a short ad is watched (or paid version).
    final withoutCost = await HelperChoice.ask(context, 'يحتسب كخطأ');
    if (withoutCost == null || !mounted || _done) return;
    setState(() {
      if (!withoutCost) _hints++;
      _hinted.add(hidden.first);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF1B2740),
    extendBodyBehindAppBar: true,
    appBar: floatingBar(
      title: Text('🔤 المرحلة ${widget.stage.number}: تركيب الكلمات'),
      actions: [
        IconButton(
          key: const ValueKey('words-help'),
          tooltip: 'كيف ألعب؟',
          onPressed: () =>
              GameIntro.show(context, StageKind.words, force: true),
          icon: const Icon(Icons.help_outline),
        ),
      ],
    ),
    body: StageBackdrop(
      image: 'assets/backgrounds/stage_words.jpg',
      child: SafeArea(child: _reveal ? _result() : _play()),
    ),
  );

  Widget _result() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: StageResultCard(
        stage: widget.stage,
        stars: _stars,
        hint:
            'وجدت الكلمات الخمس: ${_theme.words.join('، ')}.'
            '${_stars == 3 ? ' عين لا تخطئ! 🔤' : ' قلّل المحاولات الخاطئة والتلميحات لتأخذ نجومًا أكثر.'}',
        onNext: () => Navigator.pop(context, 'next'),
        onMap: () => Navigator.pop(context),
        onRetry: () => Navigator.pop(context, 'retry'),
      ),
    ),
  );

  Widget _play() => Column(
    children: [
      // The parchment starts about 13% down the picture: keep the emoji on it.
      SizedBox(
        height: max(
          6,
          MediaQuery.sizeOf(context).height * .125 -
              MediaQuery.paddingOf(context).top,
        ),
      ),
      ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            color: const Color(0x55FFF3D6),
            child: Text(
              _theme.picture,
              key: const ValueKey('words-picture'),
              style: const TextStyle(fontSize: 48),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        'ما الكلمات التي توحي بها الصورة؟ (${_found.length}/${_theme.words.length})',
        style: const TextStyle(
          color: Color(0xFF3A2410),
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [for (final w in _theme.words) _slot(w)],
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(30, 8, 30, 46),
          child: LayoutBuilder(
            builder: (context, box) {
              final cell = min(box.maxWidth, box.maxHeight) / _grid.size;
              return Center(
                child: GestureDetector(
                  key: const ValueKey('words-grid'),
                  // The line starts where the finger touched, not after the slop.
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: (d) => _start(d.localPosition, cell),
                  onPanUpdate: (d) => _move(d.localPosition, cell),
                  onPanEnd: (_) => _end(),
                  onPanCancel: _end,
                  onTapDown: (d) => _start(d.localPosition, cell),
                  onTapUp: (_) => _end(),
                  child: CustomPaint(
                    size: Size(cell * _grid.size, cell * _grid.size),
                    painter: _GridPainter(
                      grid: _grid,
                      cell: cell,
                      found: _found,
                      words: _theme.words,
                      selection: _selection,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OutlinedButton.icon(
          key: const ValueKey('words-hint'),
          onPressed: _done ? null : _hint,
          style: OutlinedButton.styleFrom(
            foregroundColor: raceGold,
            side: const BorderSide(color: raceGold),
            backgroundColor: const Color(0x9910192E),
          ),
          icon: const Text('💡'),
          label: const Text('تلميح: أول حرف (يحسب كخطأ)'),
        ),
      ),
    ],
  );

  /// A blank for a word: one box per letter, filled when it is found (the
  /// first letter shows after a hint).
  Widget _slot(String word) {
    final found = _found.containsKey(word);
    final color = WordGameScreen.colors[_theme.words.indexOf(word)];
    return Container(
      key: ValueKey('slot-$word'),
      // The same size before and after, so the grid below never moves.
      width: word.length * 20.0 + 24,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: found ? color.withValues(alpha: .85) : const Color(0xCC10192E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: found ? Colors.white : raceGold),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: found
            ? Text(
                word,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              )
            : Text(
                _hinted.contains(word)
                    ? '${word[0]} ${List.filled(word.length - 1, '＿').join(' ')}'
                    : List.filled(word.length, '＿').join(' '),
                style: const TextStyle(color: raceGold, fontSize: 20),
              ),
      ),
    );
  }

  @visibleForTesting
  WordGrid get gridForTest => _grid;
  @visibleForTesting
  WordTheme get themeForTest => _theme;
  @visibleForTesting
  int get wrongForTest => _wrong;
  @visibleForTesting
  int get foundForTest => _found.length;
}

class _GridPainter extends CustomPainter {
  final WordGrid grid;
  final double cell;
  final Map<String, List<Cell>> found;
  final List<String> words;
  final List<Cell> selection;
  _GridPainter({
    required this.grid,
    required this.cell,
    required this.found,
    required this.words,
    required this.selection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      Paint()..color = const Color(0xB310192E),
    );
    for (final e in found.entries) {
      _capsule(canvas, e.value, WordGameScreen.colors[words.indexOf(e.key)]);
    }
    if (selection.isNotEmpty) {
      _capsule(canvas, selection, raceGold.withValues(alpha: .8));
    }
    for (var r = 0; r < grid.size; r++) {
      for (var c = 0; c < grid.size; c++) {
        final painter = TextPainter(
          text: TextSpan(
            text: grid.letters[r][c],
            style: TextStyle(
              color: Colors.white,
              fontSize: cell * .5,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout();
        painter.paint(
          canvas,
          Offset(
            (c + .5) * cell - painter.width / 2,
            (r + .5) * cell - painter.height / 2,
          ),
        );
      }
    }
  }

  void _capsule(Canvas canvas, List<Cell> cells, Color color) {
    final a = Offset(
      (cells.first.$2 + .5) * cell,
      (cells.first.$1 + .5) * cell,
    );
    final b = Offset((cells.last.$2 + .5) * cell, (cells.last.$1 + .5) * cell);
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color.withValues(alpha: .6)
        ..strokeWidth = cell * .8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GridPainter old) => true;
}
