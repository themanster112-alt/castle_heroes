import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

/// Gentle motions shared by the journey. Each one stays still when the phone
/// asks for less motion.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Shakes its child when [shakes] grows (a wrong answer) and gives it a small
/// hop when [hops] grows (a right one).
class Nudge extends StatefulWidget {
  final int shakes, hops;
  final Widget child;
  const Nudge({super.key, this.shakes = 0, this.hops = 0, required this.child});

  @override
  State<Nudge> createState() => _NudgeState();
}

class _NudgeState extends State<Nudge> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool _shake = true;

  @override
  void didUpdateWidget(Nudge old) {
    super.didUpdateWidget(old);
    if (reduceMotion(context)) return;
    if (widget.shakes > old.shakes) {
      _shake = true;
      _move.forward(from: 0);
    } else if (widget.hops > old.hops) {
      _shake = false;
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _move,
    child: widget.child,
    builder: (context, child) {
      final t = _move.value;
      if (t == 0 || t == 1) return child!;
      final fade = 1 - t;
      return _shake
          ? Transform.translate(
              offset: Offset(sin(t * pi * 6) * 9 * fade, 0),
              child: child,
            )
          : Transform.translate(
              offset: Offset(0, -sin(t * pi) * 10),
              child: Transform.scale(
                scale: 1 + sin(t * pi) * .06,
                child: child,
              ),
            );
    },
  );
}

/// A soft golden ring that keeps swelling and fading behind its child (the
/// stage to play now).
class PulseRing extends StatefulWidget {
  final double size;
  final Widget child;
  const PulseRing({super.key, required this.size, required this.child});

  @override
  State<PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<PulseRing>
    with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _beat.stop();
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      // The ring spreads beyond the stage without moving it.
      if (_beat.isAnimating)
        Positioned.fill(
          child: OverflowBox(
            maxWidth: widget.size * 1.6,
            maxHeight: widget.size * 1.6,
            child: AnimatedBuilder(
              animation: _beat,
              builder: (context, _) {
                final t = _beat.value;
                return IgnorePointer(
                  child: Container(
                    width: widget.size * (1 + t * .55),
                    height: widget.size * (1 + t * .55),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFFFC928).withValues(alpha: 1 - t),
                        width: 4,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      widget.child,
    ],
  );
}

/// The player's hero standing on the map: breathes gently and hops in when
/// it reaches a new stage.
class MapHero extends StatefulWidget {
  final String asset;
  final double height;
  const MapHero({super.key, required this.asset, this.height = 64});

  @override
  State<MapHero> createState() => _MapHeroState();
}

class _MapHeroState extends State<MapHero> with TickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _breath.stop();
      _hop.value = 1;
    } else {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
      if (_hop.value == 0 && !_hop.isAnimating) _hop.forward();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_breath, _hop]),
    builder: (context, child) {
      final hop = Curves.easeOut.transform(_hop.value);
      // In: drops from above with a little bounce.
      final drop = (1 - hop) * -40 + sin(hop * pi) * -10;
      return Opacity(
        opacity: hop.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, drop - _breath.value * 3),
          child: Transform.scale(
            scale: 1 + _breath.value * .03,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      );
    },
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        // A soft shadow on the ground.
        Container(
          width: widget.height * .55,
          height: 8,
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Image.asset(
            widget.asset,
            height: widget.height,
            fit: BoxFit.contain,
          ),
        ),
      ],
    ),
  );
}

/// Coloured paper bursting out and falling (three stars).
class Confetti extends StatefulWidget {
  final Size size;

  /// The paper colours (gold sparkles when a gate opens).
  final List<Color>? colors;
  const Confetti({super.key, this.size = const Size(320, 260), this.colors});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  final _pieces = <_Piece>[];

  @override
  void initState() {
    super.initState();
    final random = Random();
    final colors =
        widget.colors ??
        const [
          Color(0xFFFFC928),
          Color(0xFFE53935),
          Color(0xFF43A047),
          Color(0xFF1E88E5),
          Color(0xFFFB8C00),
          Color(0xFF8E24AA),
        ];
    for (var i = 0; i < 58; i++) {
      final angle = -pi / 2 + (random.nextDouble() - .5) * pi * 1.1;
      final speed = 220 + random.nextDouble() * 260;
      _pieces.add(
        _Piece(
          Offset(cos(angle) * speed, sin(angle) * speed),
          i % 4 == 0 ? const Color(0xFFFFD54F) : colors[i % colors.length],
          random.nextDouble() * pi,
          (random.nextDouble() - .5) * 14,
          // Every fourth piece is a gold star, bigger than the paper.
          i % 4 == 0
              ? 11 + random.nextDouble() * 7
              : 5 + random.nextDouble() * 5,
          star: i % 4 == 0,
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!reduceMotion(context) && _time.value == 0 && !_time.isAnimating) {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SizedBox.fromSize(
      size: widget.size,
      child: AnimatedBuilder(
        animation: _time,
        builder: (context, _) => _time.value == 0 || _time.value == 1
            ? const SizedBox.shrink()
            : CustomPaint(painter: _ConfettiPainter(_pieces, _time.value)),
      ),
    ),
  );
}

class _Piece {
  final Offset velocity;
  final Color color;
  final double turn, spin, size;
  final bool star;
  const _Piece(
    this.velocity,
    this.color,
    this.turn,
    this.spin,
    this.size, {
    this.star = false,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double progress;
  _ConfettiPainter(this.pieces, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * 2.2;
    final origin = Offset(size.width / 2, size.height * .55);
    final paint = Paint();
    for (final p in pieces) {
      // Thrown out, slowed by the air, pulled down.
      final at = origin + p.velocity * (t * .55) + Offset(0, 260 * t * t);
      paint.color = p.color.withValues(alpha: (1.4 - progress).clamp(0, 1));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(p.turn + p.spin * t);
      if (p.star) {
        canvas.drawPath(starPath(p.size), paint);
        // A white glint in the middle.
        canvas.drawCircle(
          Offset.zero,
          p.size * .18,
          Paint()..color = Colors.white.withValues(alpha: paint.color.a),
        );
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * .55,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

/// Soft white clouds drifting slowly across (over the map).
class DriftingClouds extends StatefulWidget {
  const DriftingClouds({super.key});

  @override
  State<DriftingClouds> createState() => _DriftingCloudsState();
}

class _DriftingCloudsState extends State<DriftingClouds>
    with SingleTickerProviderStateMixin {
  late final _wind = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 70),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _wind.stop();
    } else if (!_wind.isAnimating) {
      _wind.repeat();
    }
  }

  @override
  void dispose() {
    _wind.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: _wind.isAnimating
        ? AnimatedBuilder(
            animation: _wind,
            builder: (context, _) =>
                CustomPaint(painter: _CloudPainter(_wind.value)),
          )
        : const SizedBox.expand(),
  );
}

class _CloudPainter extends CustomPainter {
  final double time;
  _CloudPainter(this.time);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    // Three clouds at different heights and speeds.
    for (final (row, speed, scale, start) in const [
      (.14, 1.0, 1.0, .0),
      (.48, .7, .8, .45),
      (.8, 1.3, .9, .7),
    ]) {
      final span = size.width + 260;
      final x = ((time * speed + start) % 1) * span - 130;
      final y = size.height * row;
      for (final (dx, dy, r) in const [
        (0.0, 0.0, 34.0),
        (34.0, -12.0, 40.0),
        (72.0, 0.0, 32.0),
        (36.0, 10.0, 30.0),
      ]) {
        canvas.drawCircle(
          Offset(x + dx * scale, y + dy * scale),
          r * scale,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CloudPainter old) => old.time != time;
}

/// The moment between a question appearing and its answers appearing, so the
/// player reads the question first (owner's choice). Tests set it to zero.
abstract final class AnswerPause {
  /// Half a second (owner's choice) for the castle questions, the pictures
  /// and the vault.
  static Duration pause = const Duration(milliseconds: 500);

  /// The same beat for the games that name it apart from the castle.
  static Duration get short => pause;
}

/// Holds its answers back (invisible and untouchable) until [shown], then
/// fades them in. The space stays, so nothing jumps.
class AnswersGate extends StatelessWidget {
  final bool shown;
  final List<Widget> children;
  const AnswersGate({super.key, required this.shown, required this.children});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !shown,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: Duration(milliseconds: reduceMotion(context) ? 0 : 350),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Turns true after [AnswerPause.pause] each time [resetKey] changes (a new
/// question), for the games that show their answers on their own.
class AnswerPauseBuilder extends StatefulWidget {
  final Object resetKey;

  /// How long to wait (the castle pause by default).
  final Duration? pause;
  final Widget Function(BuildContext context, bool shown) builder;
  const AnswerPauseBuilder({
    super.key,
    required this.resetKey,
    required this.builder,
    this.pause,
  });

  @override
  State<AnswerPauseBuilder> createState() => _AnswerPauseBuilderState();
}

class _AnswerPauseBuilderState extends State<AnswerPauseBuilder> {
  bool _shown = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    final wait = widget.pause ?? AnswerPause.pause;
    _shown = wait == Duration.zero;
    if (!_shown) {
      _timer = Timer(wait, () {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  @override
  void didUpdateWidget(AnswerPauseBuilder old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  // A new question is a new subtree, so its answers start hidden (they would
  // otherwise fade out slowly, as a flash of the old ones, before coming back).
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(widget.resetKey),
    child: widget.builder(context, _shown),
  );
}

/// A five point star of radius [r] around the origin.
Path starPath(double r) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final radius = i.isEven ? r : r * .45;
    final angle = -pi / 2 + i * pi / 5;
    final point = Offset(cos(angle) * radius, sin(angle) * radius);
    i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
  }
  return path..close();
}

/// A letter that flies from its tile to its slot on top of the screen, then
/// calls [onDone] (the caller removes it).
class FlyingLetter extends StatefulWidget {
  final String letter;
  final Rect from, to;
  final VoidCallback onDone;
  const FlyingLetter({
    super.key,
    required this.letter,
    required this.from,
    required this.to,
    required this.onDone,
  });

  @override
  State<FlyingLetter> createState() => _FlyingLetterState();
}

class _FlyingLetterState extends State<FlyingLetter>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void initState() {
    super.initState();
    _time.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _time,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(_time.value);
        final rect = Rect.lerp(widget.from, widget.to, t)!;
        // A small arc upward in the middle of the flight.
        final lift = sin(t * pi) * 26;
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect.shift(Offset(0, -lift)),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.lerp(
                    const Color(0xFFE9D3A0),
                    const Color(0xFF14100B),
                    t,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFFC928), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0x99FFC928),
                      blurRadius: 10 * sin(t * pi),
                    ),
                  ],
                ),
                child: Text(
                  widget.letter,
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.none,
                    color: Color.lerp(const Color(0xFF3B2412), Colors.white, t),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// A slim bar that floats over the painted room: the title and the back arrow
/// sit on the picture, with no black strip (owner's wish). The page must set
/// `extendBodyBehindAppBar: true`.
AppBar floatingBar({
  Widget? title,
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  const shadows = [Shadow(color: Colors.black, blurRadius: 6)];
  return AppBar(
    title: title,
    leading: leading,
    actions: actions,
    bottom: bottom,
    centerTitle: true,
    toolbarHeight: 40,
    backgroundColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor: Colors.white,
    titleTextStyle: const TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.bold,
      shadows: shadows,
    ),
    iconTheme: const IconThemeData(color: Colors.white, shadows: shadows),
    actionsIconTheme: const IconThemeData(
      color: Colors.white,
      shadows: shadows,
    ),
  );
}

/// Counts a number up (or down) to [value] and gives it a small pop when it
/// changes: points that are won feel won. The first value shows at once.
class CountUp extends StatefulWidget {
  final int value;
  final TextStyle? style;
  final String suffix;
  const CountUp({super.key, required this.value, this.style, this.suffix = ''});

  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late int _from = widget.value;

  @override
  void didUpdateWidget(CountUp old) {
    super.didUpdateWidget(old);
    if (widget.value == old.value) return;
    if (reduceMotion(context)) {
      _from = widget.value;
      return;
    }
    _from = _shown;
    _time.forward(from: 0);
  }

  int get _shown {
    final t = Curves.easeOutCubic.transform(_time.value);
    return (_from + (widget.value - _from) * t).round();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _time,
    builder: (context, _) {
      final t = _time.value;
      final up = widget.value >= _from;
      return Transform.scale(
        scale: t == 0 || t == 1 ? 1 : 1 + sin(t * pi) * .25,
        child: Text(
          '${t == 0 || t == 1 ? widget.value : _shown}${widget.suffix}',
          style: widget.style?.copyWith(
            color: t == 0 || t == 1
                ? widget.style?.color
                : up
                ? const Color(0xFFFFE27A)
                : const Color(0xFFFF8A80),
          ),
        ),
      );
    },
  );
}

/// What an answer button does when the answer is known: the right one pops
/// and throws sparks, a wrong one shakes. [result] is 0 (none), 1 (right) or
/// 2 (wrong); it reacts when it changes.
class AnswerReact extends StatefulWidget {
  final int result;
  final Widget child;
  const AnswerReact({super.key, required this.result, required this.child});

  @override
  State<AnswerReact> createState() => _AnswerReactState();
}

class _AnswerReactState extends State<AnswerReact>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void didUpdateWidget(AnswerReact old) {
    super.didUpdateWidget(old);
    if (widget.result != 0 && old.result == 0 && !reduceMotion(context)) {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _time,
    child: widget.child,
    builder: (context, child) {
      final t = _time.value;
      if (t == 0 || t == 1) return child!;
      if (widget.result == 2) {
        return Transform.translate(
          offset: Offset(sin(t * pi * 7) * 10 * (1 - t), 0),
          child: child,
        );
      }
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Transform.scale(scale: 1 + sin(t * pi) * .07, child: child),
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _SparkPainter(t))),
          ),
        ],
      );
    },
  );
}

class _SparkPainter extends CustomPainter {
  final double t;
  _SparkPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final paint = Paint();
    for (var i = 0; i < 12; i++) {
      final angle = i * pi / 6;
      // Sparks leave the edges of the button along its width.
      final reach = (size.width / 2 + 14) * Curves.easeOut.transform(t);
      final spot =
          centre +
          Offset(cos(angle) * reach, sin(angle) * (size.height / 2 + 10 * t));
      paint.color = (i.isEven ? const Color(0xFFFFD54F) : Colors.white)
          .withValues(alpha: (1 - t).clamp(0, 1));
      canvas.drawCircle(spot, 3.5 * (1 - t) + 1, paint);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t;
}
