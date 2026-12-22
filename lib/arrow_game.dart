import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'arrow_puzzle.dart';
import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart';

/// "سحب الأسهم": pull every arrow off the board. An arrow slides out in the
/// way its head points; if another arrow stands in its way it bumps back and
/// the mistake costs stars. Children never lose the stage; the grown-ups do
/// after too many mistakes.
class ArrowScreen extends StatefulWidget {
  final JourneyStage stage;
  final Random? random;
  const ArrowScreen({super.key, required this.stage, this.random});

  /// Mistakes (and hints) that still give three, two and one star, and the
  /// most a grown-up may make (0 stars after it).
  ///
  /// The first two cycles are easy (small boards): there one mistake already
  /// costs the third star.
  static (int, int, int) limits(WarriorAge age, [int cycle = 99]) {
    final easy = cycle < 2;
    return age == WarriorAge.child
        ? (easy ? 0 : 3, 7, 1 << 20)
        : (easy ? 0 : 2, 4, 6);
  }

  /// From the fifth cycle on the arrows are thin and all one colour: the
  /// player can no longer tell them apart by colour.
  static bool singleColour(int cycle) => cycle >= 4;

  /// The board of a cycle: it keeps growing with the stages, so a player far
  /// along the journey meets more and longer arrows on a bigger board.
  static ArrowBoard boardFor(WarriorAge age, int cycle, Random random) {
    final c = min(cycle, 10);
    // The late stages are packed mazes of long, winding arrows on a big
    // board; the early ones have a few arrows on a small one.
    if (age == WarriorAge.child ? c >= 4 : c >= 3) {
      return age == WarriorAge.child
          ? ArrowBoard.generateDense(
              rows: 9 + min(3, c - 4),
              cols: 7,
              maxLength: 5 + min(2, (c - 4) ~/ 2),
              fill: .7,
              random: random,
            )
          : ArrowBoard.generateDense(
              rows: 14 + min(5, (c - 3) * 2),
              cols: 9 + min(2, (c - 3) ~/ 2),
              maxLength: 6 + min(3, c - 3),
              fill: .85,
              random: random,
            );
    }
    return age == WarriorAge.child
        ? ArrowBoard.generate(
            rows: 8 + min(3, c),
            cols: 6 + min(1, c ~/ 3),
            count: 7 + c * 3,
            maxLength: 4,
            random: random,
          )
        : ArrowBoard.generate(
            rows: 11 + min(2, c),
            cols: 7 + min(1, c ~/ 2),
            count: 14 + c * 4,
            maxLength: 5,
            random: random,
          );
  }

  static const palette = [
    Color(0xFF4FC3F7),
    Color(0xFFFFB74D),
    Color(0xFF81C784),
    Color(0xFFF06292),
    Color(0xFFBA68C8),
    Color(0xFFFFF176),
    Color(0xFF4DB6AC),
    Color(0xFFFF8A65),
  ];

  @override
  State<ArrowScreen> createState() => _ArrowScreenState();
}

class _ArrowScreenState extends State<ArrowScreen>
    with TickerProviderStateMixin {
  late final Random _random = widget.random ?? widget.stage.random;
  late final ArrowBoard _board = _makeBoard();
  final _notifier = _Repaint();
  final _exiting = <int, AnimationController>{};
  AnimationController? _shake;
  int? _shaken, _shaker, _hinted;
  int _mistakes = 0, _hints = 0, _bumps = 0;
  bool _done = false, _reveal = false;

  bool get _child => widget.stage.age == WarriorAge.child;

  ArrowBoard _makeBoard() =>
      ArrowScreen.boardFor(widget.stage.age, widget.stage.cycle, _random);

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.microtask(() async {
        if (mounted) await GameIntro.show(context, StageKind.arrows);
      }),
    );
  }

  @override
  void dispose() {
    for (final c in _exiting.values) {
      c.dispose();
    }
    _shake?.dispose();
    _notifier.dispose();
    super.dispose();
  }

  int get _penalty => _mistakes + _hints;

  int get _stars {
    final (three, two, most) = ArrowScreen.limits(
      widget.stage.age,
      widget.stage.cycle,
    );
    if (_penalty > most) return 0;
    return _penalty <= three
        ? 3
        : _penalty <= two
        ? 2
        : 1;
  }

  bool get _failed =>
      _penalty > ArrowScreen.limits(widget.stage.age, widget.stage.cycle).$3;

  void _finish() {
    if (_done) return;
    _done = true;
    unawaited(JourneyProgress.record(widget.stage, _stars));
    Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _reveal = true);
    });
  }

  void _tap(Offset at, double cell) {
    if (_done) return;
    // The nearest arrow line to the finger (a little forgiving).
    int? hit;
    var best = cell * .6;
    for (var i = 0; i < _board.pieces.length; i++) {
      if (_board.removed.contains(i)) continue;
      final pts = [
        for (final (r, c) in _board.pieces[i].cells)
          Offset((c + .5) * cell, (r + .5) * cell),
      ];
      for (var k = 0; k + 1 < pts.length; k++) {
        final d = _distance(at, pts[k], pts[k + 1]);
        if (d < best) {
          best = d;
          hit = i;
        }
      }
    }
    if (hit == null) return;
    final blocker = _board.blocker(hit);
    setState(() => _hinted = null);
    if (blocker != null) {
      _mistakes++;
      _bumps++;
      unawaited(GameAudio.effect(_bumps.isOdd ? 'arrow_bump' : 'arrow_bump2'));
      _shaken = hit;
      _shaker = blocker;
      _shake?.dispose();
      _shake =
          AnimationController(
              vsync: this,
              duration: const Duration(milliseconds: 380),
            )
            ..addListener(_notifier.ping)
            ..forward().whenComplete(() {
              _shaken = _shaker = null;
              _notifier.ping();
            });
      if (_failed) _finish();
      setState(() {});
      return;
    }
    _board.pull(hit);
    unawaited(GameAudio.effect('arrow_slide'));
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..addListener(_notifier.ping);
    _exiting[hit] = controller;
    controller.forward().whenComplete(() {
      _exiting.remove(hit);
      controller.dispose();
      _notifier.ping();
    });
    if (_board.cleared) {
      unawaited(GameAudio.effect('win'));
      _finish();
    }
    setState(() {});
  }

  /// A hint: one arrow that can leave now glows. It costs like a mistake,
  /// unless the player watches a short ad (or has the paid version).
  Future<void> _hint() async {
    if (_done) return;
    final free = _board.free;
    if (free == null) return;
    final withoutCost = await HelperChoice.ask(context, 'يحتسب كخطأ');
    if (withoutCost == null || !mounted || _done) return;
    setState(() {
      if (!withoutCost) _hints++;
      _hinted = free;
    });
    if (_failed) _finish();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0E1A2B),
    extendBodyBehindAppBar: true,
    appBar: floatingBar(
      title: Text('🏹 المرحلة ${widget.stage.number}: سحب الأسهم'),
      actions: [
        IconButton(
          key: const ValueKey('arrows-help'),
          tooltip: 'كيف ألعب؟',
          onPressed: () =>
              GameIntro.show(context, StageKind.arrows, force: true),
          icon: const Icon(Icons.help_outline),
        ),
      ],
    ),
    body: StageBackdrop(
      image: 'assets/backgrounds/stage_arrows.jpg',
      shade: 0,
      child: SafeArea(child: _reveal ? _result() : _play()),
    ),
  );

  Widget _result() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: StageResultCard(
        stage: widget.stage,
        stars: _stars,
        hint: _board.cleared
            ? 'سحبت كل الأسهم وأخطأت $_mistakes مرة'
                  '${_hints > 0 ? ' واستعنت بـ $_hints تلميح' : ''}.'
                  '${_stars == 3 ? ' عقل مدبّر! 🏹' : ' قلّل الأخطاء لتأخذ نجومًا أكثر.'}'
            : 'اصطدمت كثيرًا! فكّر أي سهم طريقه فارغ قبل أن تسحبه.',
        onNext: () => Navigator.pop(context, 'next'),
        onMap: () => Navigator.pop(context),
        onRetry: () => Navigator.pop(context, 'retry'),
      ),
    ),
  );

  Widget _play() {
    final (three, two, _) = ArrowScreen.limits(
      widget.stage.age,
      widget.stage.cycle,
    );
    final stars = _stars;
    return Column(
      children: [
        const SizedBox(height: 8),
        Text(
          'متبقّي ${_board.left} سهم • الأخطاء: $_mistakes • '
          '${'⭐' * stars}${'☆' * (3 - stars)}',
          key: const ValueKey('arrows-status'),
          style: const TextStyle(
            color: raceGold,
            fontSize: 16,
            shadows: [Shadow(blurRadius: 8)],
          ),
        ),
        if (!_child)
          Text(
            'ثلاث نجوم حتى $three، نجمتان حتى $two',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        Expanded(
          child: Padding(
            // The slate of the picture sits inside its golden frame.
            padding: const EdgeInsets.fromLTRB(40, 36, 40, 36),
            child: LayoutBuilder(
              builder: (context, box) {
                final cell = min(
                  box.maxWidth / _board.cols,
                  box.maxHeight / _board.rows,
                );
                return Center(
                  child: GestureDetector(
                    key: const ValueKey('arrows-board'),
                    onTapDown: (d) => _tap(d.localPosition, cell),
                    child: CustomPaint(
                      size: Size(cell * _board.cols, cell * _board.rows),
                      painter: _ArrowPainter(
                        board: _board,
                        cell: cell,
                        exiting: _exiting,
                        shake: _shake,
                        shaken: _shaken,
                        shaker: _shaker,
                        hinted: _hinted,
                        single: ArrowScreen.singleColour(widget.stage.cycle),
                        repaint: _notifier,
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
            key: const ValueKey('arrows-hint'),
            onPressed: _done ? null : _hint,
            style: OutlinedButton.styleFrom(
              foregroundColor: raceGold,
              side: const BorderSide(color: raceGold),
              backgroundColor: const Color(0x9910192E),
            ),
            icon: const Text('💡'),
            label: const Text('تلميح (يحسب كخطأ)'),
          ),
        ),
      ],
    );
  }

  @visibleForTesting
  ArrowBoard get boardForTest => _board;
  @visibleForTesting
  int get mistakesForTest => _mistakes;
  @visibleForTesting
  bool get doneForTest => _done;
}

double _distance(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final t =
      ((p - a).dx * ab.dx + (p - a).dy * ab.dy) /
      (ab.dx * ab.dx + ab.dy * ab.dy);
  final q = a + ab * t.clamp(0.0, 1.0);
  return (p - q).distance;
}

class _Repaint extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _ArrowPainter extends CustomPainter {
  final ArrowBoard board;
  final double cell;
  final Map<int, AnimationController> exiting;
  final AnimationController? shake;
  final int? shaken, shaker, hinted;

  /// Thin arrows, all of one colour (the hard cycles).
  final bool single;
  _ArrowPainter({
    required this.board,
    required this.cell,
    required this.exiting,
    required this.shake,
    required this.shaken,
    required this.shaker,
    required this.hinted,
    required this.single,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final dots = Paint()..color = const Color(0x22FFFFFF);
    for (var r = 0; r < board.rows; r++) {
      for (var c = 0; c < board.cols; c++) {
        canvas.drawCircle(
          Offset((c + .5) * cell, (r + .5) * cell),
          cell * .05,
          dots,
        );
      }
    }
    for (var i = 0; i < board.pieces.length; i++) {
      final leaving = exiting[i];
      if (board.removed.contains(i) && leaving == null) continue;
      _draw(canvas, i, leaving?.value);
    }
  }

  void _draw(Canvas canvas, int i, double? out) {
    final piece = board.pieces[i];
    var pts = [
      for (final (r, c) in piece.cells)
        Offset((c + .5) * cell, (r + .5) * cell),
    ];
    final (dr, dc) = piece.dir;
    var length = 0.0;
    for (var k = 0; k + 1 < pts.length; k++) {
      length += (pts[k + 1] - pts[k]).distance;
    }
    if (out != null) {
      // The line runs on past the head, straight, and the arrow slides along.
      final way = board.ray(piece).length + 1;
      final extra = way + piece.cells.length + 1;
      final path = [
        ...pts,
        for (var k = 1; k <= extra; k++)
          pts.last + Offset(dc * cell * k, dr * cell * k),
      ];
      final travel = (way * cell + length) * Curves.easeIn.transform(out);
      pts = _slice(path, travel, travel + length);
    }
    var shift = Offset.zero;
    if ((i == shaken || i == shaker) && shake != null) {
      final t = shake!.value;
      final amount = sin(t * pi * 6) * (1 - t) * cell * .12;
      shift = i == shaken
          ? Offset(dc * amount, dr * amount)
          : Offset(-dr * amount, dc * amount);
    }
    final base = single
        ? const Color(0xFFBFEFFF)
        : ArrowScreen.palette[i % ArrowScreen.palette.length];
    final blockedNow = i == shaken;
    final color = blockedNow
        ? Color.lerp(base, Colors.redAccent, 1 - (shake?.value ?? 1))!
        : base;
    canvas.save();
    canvas.translate(shift.dx, shift.dy);
    final stroke = cell * (single ? .13 : .26);
    if (i == hinted) {
      canvas.drawPath(
        _path(pts),
        Paint()
          ..color = Colors.white.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 1.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * .12),
      );
    }
    canvas.drawPath(
      _path(pts),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // The head: a triangle pointing the way the last step goes.
    final tip = pts.last, before = pts[pts.length - 2];
    final d = (tip - before) / (tip - before).distance;
    final side = Offset(-d.dy, d.dx);
    final w = single ? .17 : .26;
    final head = Path()
      ..moveTo(tip.dx + d.dx * cell * .34, tip.dy + d.dy * cell * .34)
      ..lineTo(
        tip.dx - d.dx * cell * .1 + side.dx * cell * w,
        tip.dy - d.dy * cell * .1 + side.dy * cell * w,
      )
      ..lineTo(
        tip.dx - d.dx * cell * .1 - side.dx * cell * w,
        tip.dy - d.dy * cell * .1 - side.dy * cell * w,
      )
      ..close();
    canvas.drawPath(head, Paint()..color = color);
    canvas.restore();
  }

  Path _path(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  /// The part of a line between two distances along it.
  List<Offset> _slice(List<Offset> path, double from, double to) {
    final out = <Offset>[];
    var at = 0.0;
    for (var k = 0; k + 1 < path.length; k++) {
      final a = path[k], b = path[k + 1];
      final len = (b - a).distance;
      if (at + len >= from && at <= to) {
        final s = max(0.0, from - at) / len, e = min(len, to - at) / len;
        final p0 = Offset.lerp(a, b, s)!, p1 = Offset.lerp(a, b, e)!;
        if (out.isEmpty) out.add(p0);
        out.add(p1);
      }
      at += len;
    }
    if (out.length < 2) {
      final last = path.last;
      return [last, last + const Offset(.01, 0)];
    }
    return out;
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => true;
}
