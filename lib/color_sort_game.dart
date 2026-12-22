import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'color_sort.dart';
import 'game_intro.dart';
import 'helper_choice.dart';
import 'ads.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'premium.dart';
import 'race_game.dart';

/// "فرز الألوان": pour the coloured layers from tube to tube until every tube
/// holds one colour. There is no failing: the stars come from the number of
/// pours (a hint adds a few more).
class ColorSortScreen extends StatefulWidget {
  final JourneyStage stage;
  final Random? random;

  /// Tests start from a board of their own.
  final SortPuzzle? puzzle;
  const ColorSortScreen({
    super.key,
    required this.stage,
    this.random,
    this.puzzle,
  });

  /// Colours of a cycle: the stages keep adding colours (and tubes).
  static int colorsFor(WarriorAge age, int cycle) {
    final c = min(cycle, 10);
    return age == WarriorAge.child ? 4 + min(4, c) : 5 + min(6, c);
  }

  /// Pours that still give three and two stars.
  static (int, int) limits(WarriorAge age, int colors) =>
      age == WarriorAge.child
      ? (colors * 4, colors * 6)
      : ((colors * 3.2).round(), (colors * 4.8).round());

  /// Vivid colours far apart from each other (the first eight are the ones
  /// children meet).
  static const palette = [
    Color(0xFFE6194B),
    Color(0xFF1F5BFF),
    Color(0xFF2DB84B),
    Color(0xFFFFE600),
    Color(0xFF9B1FD1),
    Color(0xFFFF8C00),
    Color(0xFF00E5FF),
    Color(0xFFFF3DCB),
    Color(0xFF7B4A1E),
    Color(0xFFB8F000),
    Color(0xFFE8EEF4),
  ];

  @override
  State<ColorSortScreen> createState() => _ColorSortScreenState();
}

class _ColorSortScreenState extends State<ColorSortScreen>
    with SingleTickerProviderStateMixin {
  late final Random _random = widget.random ?? widget.stage.random;
  late SortPuzzle _start =
      widget.puzzle?.copy() ??
      SortPuzzle.generate(
        colors: ColorSortScreen.colorsFor(widget.stage.age, widget.stage.cycle),
        random: _random,
      );
  late SortPuzzle _puzzle = _start.copy();
  final _history = <SortPuzzle>[];
  int? _selected, _hinted, _hintTo;

  /// The pour on screen: the tube leans over the other and the colour runs.
  _Pour? _active;
  late final AnimationController _pouring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  /// The way to the end found for the hints, good while the tubes look like
  /// [_planAt] (each search may pick another road, so it is kept).
  List<(int, int)> _plan = [];
  String _planAt = '';
  int _moves = 0, _hints = 0;

  /// The extra tube was taken (once in a stage).
  bool _extra = false;
  bool _done = false, _reveal = false;

  int get _colors => _start.colors;

  int get _stars {
    final (three, two) = ColorSortScreen.limits(widget.stage.age, _colors);
    final byMoves = _moves <= three
        ? 3
        : _moves <= two
        ? 2
        : 1;
    // Each hint takes a star (one is always left).
    return max(1, byMoves - _hints);
  }

  @override
  void dispose() {
    _pouring.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() async {
        if (mounted) await GameIntro.show(context, StageKind.colorSort);
      }),
    );
  }

  void _tap(int i) {
    if (_done || _active != null) return;
    final from = _selected;
    setState(() => _hinted = _hintTo = null);
    if (from == null) {
      if (_puzzle.tubes[i].isNotEmpty) setState(() => _selected = i);
      return;
    }
    if (from == i) {
      setState(() => _selected = null);
      return;
    }
    if (!_puzzle.canPour(from, i)) {
      unawaited(GameAudio.effect('arrow_bump'));
      // Another full tube: the finger moves to it instead.
      setState(() => _selected = _puzzle.tubes[i].isNotEmpty ? i : null);
      return;
    }
    _history.add(_puzzle.copy());
    final color = _puzzle.tubes[from].last;
    // The plan only goes on when it was made for this very board.
    final planned =
        _plan.isNotEmpty &&
        _planAt == _puzzle.arrangement &&
        _plan.first == (from, i);
    final count = _puzzle.pour(from, i);
    if (planned) {
      _plan.removeAt(0);
      _planAt = _puzzle.arrangement;
    }
    _moves++;
    unawaited(GameAudio.effect('arrow_slide'));
    setState(() {
      _selected = null;
      _active = _Pour(from, i, count, color);
    });
    _pouring.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() => _active = null);
      if (_puzzle.solved) {
        _done = true;
        unawaited(GameAudio.effect('win'));
        unawaited(JourneyProgress.record(widget.stage, _stars));
        Timer(const Duration(milliseconds: 800), () {
          if (mounted) setState(() => _reveal = true);
        });
      }
    });
  }

  void _undo() {
    if (_done || _active != null || _history.isEmpty) return;
    setState(() {
      _puzzle = _history.removeLast();
      _moves = max(0, _moves - 1);
      _selected = _hinted = _hintTo = null;
    });
  }

  /// One more, empty, tube for the stage: a short ad is watched for it (the
  /// paid version has it free). It is added to the board, to the pours that
  /// can be taken back and to the start, so undo and the hints still agree.
  Future<void> _extraTube() async {
    if (_done || _active != null || _extra) return;
    if (!Premium.owned.value) {
      if (!GameAds.rewardedReady) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('الإعلان مو جاهز هلأ، جرّب بعد شوي 🎬'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      final watch = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF10192E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: raceGold, width: 2),
          ),
          title: const Text(
            'أنبوب إضافي 🧪',
            textAlign: TextAlign.center,
            style: TextStyle(color: raceGold),
          ),
          content: const Text(
            'شاهد إعلانًا قصيرًا لتحصل على أنبوب فارغ يساعدك على الفرز.\n'
            'مرة واحدة في المرحلة، وبلا خصم نجوم.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 17, height: 1.6),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              key: const ValueKey('sort-extra-ok'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                '🎬 شاهد الإعلان',
                style: TextStyle(color: raceGold),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
          ],
        ),
      );
      if (watch != true || !mounted) return;
      if (!await GameAds.showRewarded() || !mounted) return;
    }
    if (_done || _active != null) return;
    setState(() {
      _extra = true;
      _start = _start.withEmptyTube();
      _puzzle = _puzzle.withEmptyTube();
      for (var i = 0; i < _history.length; i++) {
        _history[i] = _history[i].withEmptyTube();
      }
      _plan = [];
      _selected = _hinted = _hintTo = null;
    });
  }

  /// A hint: the pour that leads to the end. It takes a star, unless the
  /// player watches a short ad (or has the paid version). When no way out is
  /// left it says so and first takes the tubes back to the last place with one.
  Future<void> _hint() async {
    if (_done || _active != null) return;
    final step = _nextStep();
    final free = await HelperChoice.ask(context, 'ينقص نجمة');
    if (free == null || !mounted || _done) return;
    if (!free) _hints++;
    if (step == null) _rewind();
    final next = _nextStep();
    setState(() {
      _selected = null;
      _hinted = next?.$1;
      _hintTo = next?.$2;
    });
  }

  /// Back, pour by pour, to a board that can still be finished.
  void _rewind() {
    var back = _start.copy();
    var moves = 0;
    while (_history.isNotEmpty) {
      final state = _history.removeLast();
      if (state.solution(limit: 20000) != null) {
        back = state;
        moves = _history.length;
        break;
      }
      if (_history.isEmpty) moves = 0;
    }
    setState(() {
      _puzzle = back;
      _moves = moves;
      _plan = [];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('ما في حل من هون 🙈 رجّعتك لآخر نقطة فيها حل 👍'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  (int, int)? _nextStep() {
    if (_plan.isEmpty || _planAt != _puzzle.arrangement) {
      _plan = _puzzle.solution() ?? [];
      _planAt = _puzzle.arrangement;
    }
    return _plan.isEmpty ? null : _plan.first;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0E1A2B),
    extendBodyBehindAppBar: true,
    appBar: floatingBar(
      title: Text('🧪 المرحلة ${widget.stage.number}: فرز الألوان'),
      actions: [
        IconButton(
          key: const ValueKey('sort-help'),
          tooltip: 'كيف ألعب؟',
          onPressed: () =>
              GameIntro.show(context, StageKind.colorSort, force: true),
          icon: const Icon(Icons.help_outline),
        ),
      ],
    ),
    body: StageBackdrop(
      image: 'assets/backgrounds/stage_mystery.jpg',
      shade: .25,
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
            'فرزت الألوان بـ $_moves حركة'
            '${_hints > 0 ? ' واستعنت بـ $_hints تلميح' : ''}.'
            '${_stars == 3 ? ' ترتيب ممتاز! 🧪' : ' بحركات أقل تأخذ نجومًا أكثر.'}',
        onNext: () => Navigator.pop(context, 'next'),
        onMap: () => Navigator.pop(context),
        onRetry: () => Navigator.pop(context, 'retry'),
      ),
    ),
  );

  Widget _play() {
    final (three, two) = ColorSortScreen.limits(widget.stage.age, _colors);
    final stars = _stars;
    return Column(
      children: [
        const SizedBox(height: 8),
        Text(
          'الحركات: $_moves • ${'⭐' * stars}${'☆' * (3 - stars)}',
          key: const ValueKey('sort-status'),
          style: const TextStyle(
            color: raceGold,
            fontSize: 16,
            shadows: [Shadow(blurRadius: 8)],
          ),
        ),
        Text(
          'ثلاث نجوم حتى $three حركة، نجمتان حتى $two',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: LayoutBuilder(builder: (context, box) => _tubes(box)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              _button('sort-undo', '↩️', 'تراجع', _done ? null : _undo),
              _button(
                'sort-extra',
                '🧪',
                'أنبوب إضافي',
                _done || _extra ? null : _extraTube,
              ),
              _button('sort-hint', '💡', 'تلميح (−⭐)', _done ? null : _hint),
            ],
          ),
        ),
      ],
    );
  }

  Widget _button(String key, String icon, String label, VoidCallback? onTap) =>
      OutlinedButton.icon(
        key: ValueKey(key),
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: raceGold,
          side: const BorderSide(color: raceGold),
          backgroundColor: const Color(0x9910192E),
        ),
        icon: Text(icon),
        label: Text(label),
      );

  Widget _tubes(BoxConstraints box) {
    final n = _puzzle.tubes.length;
    final perRow = n <= 6 ? n : (n + 1) ~/ 2;
    final rows = (n / perRow).ceil();
    const gap = 10.0;
    final width = min(54.0, box.maxWidth / perRow - gap);
    final layer = min(
      width * .85,
      (box.maxHeight / rows - 46) / _puzzle.capacity,
    );
    final height = layer * _puzzle.capacity + 12;
    final rowHeight = height + 28;
    final top = max(0.0, (box.maxHeight - rows * rowHeight) / 2) + 14;
    // The top-left corner of each tube.
    Offset place(int i) {
      final r = i ~/ perRow, c = i % perRow;
      final inRow = min(perRow, n - r * perRow);
      final left = (box.maxWidth - inRow * (width + gap)) / 2 + gap / 2;
      return Offset(left + c * (width + gap), top + r * rowHeight);
    }

    final active = _active;
    Widget paint(int i, {bool moving = false}) {
      var tube = _puzzle.tubes[i];
      var extra = 0;
      var factor = 0.0;
      var color = 0;
      if (active != null) {
        // Both tubes already hold the result of the pour; the layers on the
        // way are drawn by their own height.
        final p = ((_pouring.value - .3) / .45).clamp(0.0, 1.0);
        if (i == active.from) {
          extra = active.count;
          factor = 1 - p;
          color = active.color;
        } else if (i == active.to) {
          tube = tube.sublist(0, tube.length - active.count);
          extra = active.count;
          factor = p;
          color = active.color;
        }
      }
      return CustomPaint(
        size: Size(width, height),
        painter: _TubePainter(
          tube,
          _puzzle.capacity,
          layer,
          glow: i == _hinted || i == _hintTo,
          hintColor: (i == _hinted || i == _hintTo) && _hinted != null
              ? ColorSortScreen.palette[_puzzle.tubes[_hinted!].last %
                    ColorSortScreen.palette.length]
              : null,
          selected: i == _selected,
          extra: extra,
          factor: factor,
          extraColor: color,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _pouring,
      builder: (context, _) {
        final children = <Widget>[
          for (var i = 0; i < n; i++)
            if (active == null || i != active.from)
              Positioned(
                left: place(i).dx,
                top: place(i).dy,
                child: GestureDetector(
                  key: ValueKey('sort-tube-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tap(i),
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 160),
                    offset: Offset(0, _selected == i ? -.12 : 0),
                    child: paint(i),
                  ),
                ),
              ),
        ];
        if (active == null && _hinted != null && _hintTo != null) {
          for (final (i, label) in [(_hinted!, 'من ⬇'), (_hintTo!, 'إلى ⬇')]) {
            children.add(
              Positioned(
                left: place(i).dx - 8,
                width: width + 16,
                top: place(i).dy - 26,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      key: ValueKey('sort-hint-chip-$i'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xEE10192E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              ColorSortScreen.palette[_puzzle
                                      .tubes[_hinted!]
                                      .last %
                                  ColorSortScreen.palette.length],
                          width: 2,
                        ),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
        }
        if (active != null) {
          final t = _pouring.value;
          final s = t < .3
              ? Curves.easeOut.transform(t / .3)
              : t < .75
              ? 1.0
              : 1 - Curves.easeIn.transform((t - .75) / .25);
          final from = place(active.from), to = place(active.to);
          final dir = to.dx >= from.dx ? 1.0 : -1.0;
          final angle = dir * 1.0 * s;
          final start = from + Offset(width / 2, height / 2);
          // The mouth ends just over the middle of the other tube.
          final mouth = to + Offset(width / 2, -8);
          final centre =
              mouth -
              Offset(height / 2 * sin(dir * 1.0), -height / 2 * cos(dir * 1.0));
          final at = Offset.lerp(start, centre, s)!;
          final p = ((t - .3) / .45).clamp(0.0, 1.0);
          if (t >= .3 && t <= .75) {
            // The thread of colour from the mouth down to the new level.
            final filled = _puzzle.tubes[active.to].length - active.count;
            final surface =
                to.dy + height - 6 - (filled + active.count * p) * layer;
            children.add(
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _StreamPainter(
                      mouth,
                      surface,
                      width * .16 * min(1.0, min(p * 6, (1 - p) * 6)),
                      ColorSortScreen.palette[active.color %
                          ColorSortScreen.palette.length],
                    ),
                  ),
                ),
              ),
            );
          }
          children.add(
            Positioned(
              left: at.dx - width / 2,
              top: at.dy - height / 2,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: angle,
                  child: paint(active.from),
                ),
              ),
            ),
          );
        }
        return SizedBox(
          width: box.maxWidth,
          height: box.maxHeight,
          child: Stack(clipBehavior: Clip.none, children: children),
        );
      },
    );
  }

  @visibleForTesting
  bool get extraForTest => _extra;
  @visibleForTesting
  (int, int)? get nextStepForTest => _nextStep();
  @visibleForTesting
  SortPuzzle get puzzleForTest => _puzzle;
  @visibleForTesting
  int get movesForTest => _moves;
  @visibleForTesting
  bool get doneForTest => _done;
}

/// A pour in progress: [count] layers of [color] go from one tube to another.
class _Pour {
  final int from, to, count, color;
  const _Pour(this.from, this.to, this.count, this.color);
}

class _StreamPainter extends CustomPainter {
  final Offset mouth;
  final double surface, width;
  final Color color;
  _StreamPainter(this.mouth, this.surface, this.width, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0.5) return;
    canvas.drawLine(
      mouth,
      Offset(mouth.dx, surface),
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StreamPainter old) => true;
}

class _TubePainter extends CustomPainter {
  final List<int> tube;
  final int capacity;
  final double layer;
  final bool glow, selected;

  /// A hint frames its two tubes in the colour that is to be poured.
  final Color? hintColor;

  /// Layers in motion, drawn on top of [tube] by this share of their height.
  final int extra, extraColor;
  final double factor;
  _TubePainter(
    this.tube,
    this.capacity,
    this.layer, {
    required this.glow,
    required this.selected,
    this.hintColor,
    this.extra = 0,
    this.factor = 0,
    this.extraColor = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndCorners(
      Offset.zero & size,
      bottomLeft: Radius.circular(size.width / 2),
      bottomRight: Radius.circular(size.width / 2),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0x33FFFFFF));
    canvas.save();
    canvas.clipRRect(body);
    for (var k = 0; k < tube.length; k++) {
      final bottom = size.height - 6 - k * layer;
      canvas.drawRect(
        Rect.fromLTWH(2, bottom - layer, size.width - 4, layer + 1),
        Paint()
          ..color =
              ColorSortScreen.palette[tube[k] % ColorSortScreen.palette.length],
      );
      if (k > 0 && tube[k] != tube[k - 1]) {
        canvas.drawLine(
          Offset(2, bottom - layer),
          Offset(size.width - 2, bottom - layer),
          Paint()
            ..color = const Color(0x55000000)
            ..strokeWidth = 1,
        );
      }
    }
    if (extra > 0 && factor > 0) {
      final bottom = size.height - 6 - tube.length * layer;
      final h = extra * layer * factor;
      canvas.drawRect(
        Rect.fromLTWH(2, bottom - h, size.width - 4, h + 1),
        Paint()
          ..color = ColorSortScreen
              .palette[extraColor % ColorSortScreen.palette.length],
      );
    }
    canvas.restore();
    // A shine down the glass.
    canvas.drawRect(
      Rect.fromLTWH(size.width * .2, 8, size.width * .1, size.height - 22),
      Paint()..color = const Color(0x22FFFFFF),
    );
    if (hintColor != null) {
      // A white edge keeps any colour readable on the dark picture.
      canvas.drawRRect(
        body.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = Colors.white,
      );
      canvas.drawRRect(
        body.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..color = hintColor!,
      );
    }
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glow || selected ? 3.5 : 2
        ..color = glow
            ? Colors.white
            : selected
            ? raceGold
            : const Color(0xCCFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_TubePainter old) => true;
}
