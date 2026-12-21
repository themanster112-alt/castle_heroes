import 'dart:math';

import 'package:flutter/material.dart';

/// The picture of the entry and home screens: the castle at sunset with the
/// two heroes standing on its road. The heroes are separate cut-outs that
/// breathe, each in its own time, on a soft shadow; the light at the castle
/// gate pulses slowly and a few specks of dust drift up.
class HomeScene extends StatelessWidget {
  const HomeScene({super.key});

  @override
  Widget build(BuildContext context) => const Stack(
    fit: StackFit.expand,
    children: [SceneBackground(), BreathingHeroes()],
  );
}

/// How the scene's picture (and the heroes over it) sit on the screen: the
/// same placement as BoxFit.cover with [alignment].
class _Placement {
  static const image = Size(948, 1659);
  static const alignment = Alignment(0, .2);

  final double scale, dx, dy;
  _Placement._(this.scale, this.dx, this.dy);

  factory _Placement.of(BoxConstraints box) {
    final scale = max(box.maxWidth / image.width, box.maxHeight / image.height);
    return _Placement._(
      scale,
      (box.maxWidth - image.width * scale) * (alignment.x + 1) / 2,
      (box.maxHeight - image.height * scale) * (alignment.y + 1) / 2,
    );
  }

  Offset point(Offset p) => Offset(dx + p.dx * scale, dy + p.dy * scale);
  Rect rect(Rect r) => Rect.fromLTWH(
    dx + r.left * scale,
    dy + r.top * scale,
    r.width * scale,
    r.height * scale,
  );
}

/// The sunset castle, its gate glowing and dust drifting in the light.
class SceneBackground extends StatefulWidget {
  const SceneBackground({super.key});

  static const asset = 'assets/backgrounds/scene_castle.jpg';

  /// The castle gate in the picture (pixels).
  static const _gate = Offset(722, 600);

  @override
  State<SceneBackground> createState() => _SceneBackgroundState();
}

class _SceneBackgroundState extends State<SceneBackground>
    with SingleTickerProviderStateMixin {
  /// One minute of loop: the glow pulses every six seconds, the dust rises.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final place = _Placement.of(box);
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            SceneBackground.asset,
            fit: BoxFit.cover,
            alignment: _Placement.alignment,
            excludeFromSemantics: true,
          ),
          IgnorePointer(
            child: CustomPaint(
              painter: _LightPainter(_clock, place, SceneBackground._gate),
            ),
          ),
        ],
      );
    },
  );
}

class _LightPainter extends CustomPainter {
  final AnimationController clock;
  final _Placement place;
  final Offset gate;
  _LightPainter(this.clock, this.place, this.gate) : super(repaint: clock);

  static final _dust = () {
    final random = Random(11);
    return [
      for (var i = 0; i < 16; i++)
        (
          x: random.nextDouble(),
          speed: 1 + random.nextInt(2),
          phase: random.nextDouble(),
          size: 1.2 + random.nextDouble() * 1.8,
          sway: random.nextDouble() * 2 * pi,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = clock.value * 60;
    // A warm glow at the gate, breathing slowly.
    final pulse = .5 + .5 * sin(seconds / 6 * 2 * pi);
    final centre = place.point(gate);
    final radius = 150 * place.scale;
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD98A).withValues(alpha: .18 + .22 * pulse),
            const Color(0x00FFD98A),
          ],
        ).createShader(Rect.fromCircle(center: centre, radius: radius)),
    );
    // Specks of dust rising through the light of the evening.
    for (final d in _dust) {
      final rise = (d.phase + seconds * d.speed / 60) % 1;
      final x = (d.x + .02 * sin(seconds * .6 + d.sway)) * size.width;
      final y = size.height * (.95 - rise * .75);
      canvas.drawCircle(
        Offset(x, y),
        d.size,
        Paint()
          ..color = const Color(0xFFFFE9B0)
              .withValues(alpha: .55 * sin(rise * pi)),
      );
    }
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.place != place;
}

/// The knight and the archer standing on the road, each breathing a little
/// from the feet up. [rise] 0 is below and hidden, 1 is standing in place (the
/// opening motion lifts them in).
class BreathingHeroes extends StatefulWidget {
  final double rise;
  const BreathingHeroes({super.key, this.rise = 1});

  /// Each hero: its asset, its place in the picture (pixels) and where in
  /// the breathing cycle it starts.
  static const _heroes = [
    (
      asset: 'assets/backgrounds/hero_knight.webp',
      place: Rect.fromLTWH(45, 530, 405, 810),
      phase: 0.0,
    ),
    (
      asset: 'assets/backgrounds/hero_lady.webp',
      place: Rect.fromLTWH(485, 540, 385, 810),
      phase: .4,
    ),
  ];

  @override
  State<BreathingHeroes> createState() => _BreathingHeroesState();
}

class _BreathingHeroesState extends State<BreathingHeroes>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final place = _Placement.of(box);
      final rise = widget.rise.clamp(0.0, 1.0);
      return Stack(
        fit: StackFit.expand,
        children: [
          for (final hero in BreathingHeroes._heroes)
            Positioned.fromRect(
              rect: place.rect(hero.place),
              child: IgnorePointer(
                child: Opacity(
                  opacity: rise,
                  child: Transform.translate(
                    offset: Offset(0, 220 * (1 - rise)),
                    child: AnimatedBuilder(
                      animation: _breath,
                      builder: (context, child) {
                        final wave = sin((_breath.value + hero.phase) * 2 * pi);
                        // In and out from the feet: the chest rises, the
                        // shoulders widen a hair.
                        return Transform(
                          alignment: const Alignment(0, .95),
                          transform: Matrix4.diagonal3Values(
                            1 + .004 * wave,
                            1 + .011 * wave,
                            1,
                          ),
                          child: child,
                        );
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          // The shadow on the road under the feet.
                          Align(
                            alignment: const Alignment(0, .97),
                            child: FractionallySizedBox(
                              widthFactor: .85,
                              heightFactor: .05,
                              child: const DecoratedBox(
                                // A soft oval: the gradient stretches with
                                // the box.
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    colors: [
                                      Color(0x88000000),
                                      Color(0x00000000),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Image.asset(
                            hero.asset,
                            fit: BoxFit.fill,
                            excludeFromSemantics: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// The name of the game, in gold, in the sky above the castle.
class GameTitle extends StatelessWidget {
  final double opacity;
  const GameTitle({super.key, this.opacity = 1});

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity.clamp(0.0, 1.0),
    child: const FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'أبطال القلعة',
        key: ValueKey('game-title'),
        style: TextStyle(
          fontFamily: 'Amiri',
          fontSize: 72,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: Color(0xFFFFE7A0),
          shadows: [
            Shadow(
              color: Color(0xFF5A3510),
              offset: Offset(0, 4),
              blurRadius: 2,
            ),
            Shadow(color: Colors.black54, blurRadius: 16),
          ],
        ),
      ),
    ),
  );
}
