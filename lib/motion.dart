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
    for (var i = 0; i < 46; i++) {
      final angle = -pi / 2 + (random.nextDouble() - .5) * pi * 1.1;
      final speed = 220 + random.nextDouble() * 260;
      _pieces.add(
        _Piece(
          Offset(cos(angle) * speed, sin(angle) * speed),
          colors[i % colors.length],
          random.nextDouble() * pi,
          (random.nextDouble() - .5) * 14,
          5 + random.nextDouble() * 5,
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
  const _Piece(this.velocity, this.color, this.turn, this.spin, this.size);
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
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * .55,
        ),
        paint,
      );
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
