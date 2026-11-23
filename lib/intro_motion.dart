import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'menu_audio.dart';

/// The opening "motion": about 4.6 s, once a day, skipped by a tap.
/// From darkness the camera starts close on the castle (cannon, a soft flash,
/// rising embers), pulls back to the title, a gold shine crosses it, the two
/// heroes rise from below, and it fades into [next], which shows the same
/// picture with the heroes standing in the same place, so there is no jump.
class IntroMotion extends StatefulWidget {
  final Widget next;
  const IntroMotion({super.key, required this.next});

  static const _key = 'intro_motion_day_v1';
  static const length = Duration(milliseconds: 4600);

  static String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  /// True on the first launch of the day; remembers that it was shown.
  static Future<bool> dueToday() async {
    // "?intro" in the web address shows it again, for trying it out.
    if (Uri.base.queryParameters.containsKey('intro')) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_key) == _today()) return false;
      await prefs.setString(_key, _today());
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  State<IntroMotion> createState() => _IntroMotionState();
}

class _IntroMotionState extends State<IntroMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: IntroMotion.length,
  );
  final _cues = <Timer>[];
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // With reduced motion (a phone or Windows setting) it still plays, calmly.
      _time.forward().whenComplete(_leave);
      void cue(int ms, String effect) => _cues.add(
        Timer(Duration(milliseconds: ms), () => GameAudio.effect(effect)),
      );
      cue(250, 'cannon');
      cue(2000, 'medal');
      _cues.add(Timer(const Duration(milliseconds: 2900), MenuAudio.playClick));
    });
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    for (final cue in _cues) {
      cue.cancel();
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => widget.next,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    for (final cue in _cues) {
      cue.cancel();
    }
    _time.dispose();
    super.dispose();
  }

  /// 0 before [from] seconds, 1 after [to], eased in between.
  static double _phase(
    double t,
    double from,
    double to, [
    Curve curve = Curves.easeInOut,
  ]) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: const ValueKey('intro-motion'),
    behavior: HitTestBehavior.opaque,
    onTap: _leave,
    child: Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedBuilder(
        animation: _time,
        builder: (context, _) {
          final t = _time.value * IntroMotion.length.inMilliseconds / 1000;
          // Reduced motion: no zoom, shake, flash, sparks or sliding; the
          // picture, the shine and the heroes only fade in.
          final calm = MediaQuery.disableAnimationsOf(context);
          // Close on the castle, then back to the whole picture.
          final pull = calm ? 1.0 : _phase(t, .1, 2.1, Curves.easeOutCubic);
          final scale = 2.4 - 1.4 * pull;
          // The cannon shakes the view for a moment.
          final shake = !calm && t > .25 && t < .75
              ? sin(t * 70) * 7 * (1 - (t - .25) / .5)
              : 0.0;
          final flash = !calm && t > .25
              ? (.32 * (1 - (t - .25) / .35)).clamp(0.0, .32)
              : 0.0;
          final heroes = calm
              ? _phase(t, 2.2, 3.0)
              : _phase(t, 2.5, 3.2, Curves.easeOutBack);
          return Stack(
            fit: StackFit.expand,
            children: [
              Transform.translate(
                offset: Offset(shake, 0),
                child: Transform.scale(
                  scale: scale,
                  // The castle sits in the lower half of the picture.
                  alignment: Alignment(0, .35 * (1 - pull) + .1 * pull),
                  child: Image.asset(
                    'assets/backgrounds/intro.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -.1),
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  painter: _EmbersPainter(t, calm ? 0 : _phase(t, .3, .9)),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(painter: _ShinePainter(_phase(t, 1.9, 2.8))),
              ),
              IntroHeroes(rise: heroes),
              // From black, and a soft flash with the cannon (never a strobe).
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 1 - _phase(t, 0, .55)),
                ),
              ),
              if (flash > 0)
                IgnorePointer(
                  child: ColoredBox(
                    color: const Color(0xFFFFE2A8).withValues(alpha: flash),
                  ),
                ),
              const Positioned(
                bottom: 18,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Text(
                    'المس الشاشة للتخطي',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The guardian (left) and the archer (right, facing in) at the bottom
/// corners. [rise] 0 is below and hidden, 1 is standing in place; the entry
/// screen keeps them standing where the opening motion left them.
class IntroHeroes extends StatelessWidget {
  final double rise;
  const IntroHeroes({super.key, this.rise = 1});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final (lane, asset) in [
          (0, 'assets/characters/guardian.png'),
          (1, 'assets/characters/archer.png'),
        ])
          Align(
            alignment: Alignment(lane == 0 ? -1.15 : 1.15, 1),
            child: FractionallySizedBox(
              heightFactor: .46,
              child: Opacity(
                opacity: rise.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, 220 * (1 - rise)),
                  child: Transform.flip(
                    flipX: lane == 1,
                    child: Image.asset(asset, excludeFromSemantics: true),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Sparks rising from the castle, fixed by a seed so every run looks alike.
class _EmbersPainter extends CustomPainter {
  final double t, appear;
  _EmbersPainter(this.t, this.appear);

  static final _sparks = () {
    final random = Random(7);
    return [
      for (var i = 0; i < 46; i++)
        (
          x: random.nextDouble(),
          speed: .12 + random.nextDouble() * .2,
          phase: random.nextDouble(),
          size: 1.2 + random.nextDouble() * 2.6,
          sway: random.nextDouble() * 2 * pi,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (appear == 0) return;
    for (final spark in _sparks) {
      final rise = (spark.phase + t * spark.speed) % 1;
      final x = (spark.x + .03 * sin(t * 2 + spark.sway)) * size.width;
      final y = size.height * (1.02 - rise * 1.1);
      final fade = appear * sin(rise * pi);
      canvas.drawCircle(
        Offset(x, y),
        spark.size * 2.4,
        Paint()
          ..color = const Color(0xFFFF8A2A).withValues(alpha: .18 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(x, y),
        spark.size,
        Paint()..color = const Color(0xFFFFD27A).withValues(alpha: .85 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_EmbersPainter old) => old.t != t || old.appear != appear;
}

/// A band of gold light crossing the title at the top of the picture.
class _ShinePainter extends CustomPainter {
  final double progress;
  _ShinePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final area = Rect.fromLTWH(
      0,
      size.height * .12,
      size.width,
      size.height * .36,
    );
    final center = -.3 + progress * 1.6;
    final band = Rect.fromLTWH(
      (center - .2) * size.width,
      area.top,
      size.width * .4,
      area.height,
    );
    canvas.save();
    canvas.clipRect(area);
    canvas.drawRect(
      band,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00FFE7A0), Color(0x66FFE7A0), Color(0x00FFE7A0)],
        ).createShader(band),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.progress != progress;
}
