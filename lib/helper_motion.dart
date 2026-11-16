import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'menu_audio.dart';

/// How a helper's card arrives after the answer.
enum HelperMotion {
  /// "سرقة الغنيمة": rises from below with two turns, lands facing the players.
  loot,

  /// "القذيفة المضاعفة" hit: shot in from the player's side, spinning, then
  /// the screen shakes with a flash.
  cannonHit,

  /// "القذيفة المضاعفة" miss: shot in the same way, then it greys and tilts.
  cannonMiss,
}

/// The card and its message lie over whatever screen is showing (an overlay,
/// not a route), let touches through, and leave by themselves.
Future<void> _show(
  BuildContext context, {
  required HelperMotion motion,
  required String message,
  required int lane,
  required String title,
  required String value,
  required String asset,
  required String sound,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return Future.value();
  final done = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => HelperMotionCard(
      motion: motion,
      message: message,
      lane: lane,
      title: title,
      value: value,
      asset: asset,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (!done.isCompleted) done.complete();
      },
    ),
  );
  overlay.insert(entry);
  unawaited(GameAudio.effect(sound));
  return done.future;
}

/// "+20" written left to right inside Arabic text.
String _signed(int points) =>
    '‎${points >= 0 ? '+' : '−'}${points.abs()}‏ نقطة';

/// After a successful steal by [lane].
Future<void> showLootStolen(
  BuildContext context, {
  required String message,
  required int lane,
  required int points,
}) => _show(
  context,
  motion: HelperMotion.loot,
  message: message,
  lane: lane,
  title: 'سرقة الغنيمة',
  value: _signed(points),
  asset: 'assets/helpers/loot_${lane == 0 ? 'blue' : 'red'}.png',
  sound: 'steal',
);

/// After an answer with the cannon armed: [points] won (doubled) or lost.
/// A miss is shorter: the loot may be offered right after it.
Future<void> showCannonResult(
  BuildContext context, {
  required String message,
  required int lane,
  required bool hit,
  required int points,
}) => _show(
  context,
  motion: hit ? HelperMotion.cannonHit : HelperMotion.cannonMiss,
  message: message,
  lane: lane,
  title: hit ? 'ضربة مضاعفة!' : 'طاشت القذيفة!',
  value: _signed(hit ? points : -points),
  asset: 'assets/helpers/cannon_${lane == 0 ? 'blue' : 'red'}.png',
  sound: hit ? 'cannon' : 'wrong',
);

class HelperMotionCard extends StatefulWidget {
  final HelperMotion motion;
  final String message, title, value, asset;
  final int lane;
  final VoidCallback onDone;
  const HelperMotionCard({
    super.key,
    required this.motion,
    required this.message,
    required this.lane,
    required this.title,
    required this.value,
    required this.asset,
    required this.onDone,
  });

  static const length = Duration(milliseconds: 3600);

  /// A missed cannon leaves sooner (the loot offer may follow).
  Duration get duration => motion == HelperMotion.cannonMiss
      ? const Duration(milliseconds: 2600)
      : length;

  @override
  State<HelperMotionCard> createState() => _HelperMotionCardState();
}

class _HelperMotionCardState extends State<HelperMotionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  static double _phase(double t, double from, double to, [Curve? curve]) =>
      (curve ?? Curves.easeInOut).transform(
        ((t - from) / (to - from)).clamp(0.0, 1.0),
      );

  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final blue = widget.lane == 0;
    final miss = widget.motion == HelperMotion.cannonMiss;
    final edge = miss
        ? const Color(0xFF8A8F99)
        : blue
        ? const Color(0xFF4AA3FF)
        : const Color(0xFFFF5A5A);
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final t = _time.value * widget.duration.inMilliseconds / 1000;
            final enter = _phase(t, 0, .8, Curves.easeOutCubic);
            final end = widget.duration.inMilliseconds / 1000;
            final leave = _phase(t, end - .5, end);
            final text = _phase(t, .8, 1.2);
            var dx = 0.0, dy = 0.0, flipY = 0.0, spin = 0.0, scale = 1.0;
            var grey = 0.0, tilt = 0.0, flash = 0.0;
            if (!calm) {
              switch (widget.motion) {
                case HelperMotion.loot:
                  dy = 320 * (1 - enter);
                  flipY = 4 * pi * (1 - enter);
                  scale = 1 + .06 * sin(_phase(t, .9, 1.4) * pi);
                case HelperMotion.cannonHit || HelperMotion.cannonMiss:
                  // From the player's side of the screen, spinning flat.
                  dx = (blue ? -1 : 1) * width * (1 - enter);
                  spin = (blue ? 1 : -1) * 4 * pi * (1 - enter);
                  scale = .6 + .4 * enter;
                  if (miss) {
                    grey = _phase(t, .8, 1.3);
                    tilt =
                        .22 * Curves.elasticOut.transform(_phase(t, .8, 1.8));
                    dy = 18 * grey;
                  } else {
                    final hit = t > .8 && t < 1.3 ? 1 - (t - .8) / .5 : 0.0;
                    dx += sin(t * 80) * 10 * hit;
                    dy += cos(t * 70) * 6 * hit;
                    flash = .45 * hit;
                    scale *= 1 + .12 * sin(_phase(t, .8, 1.2) * pi);
                  }
              }
            }
            final front = cos(flipY) >= 0;
            final card = front
                ? _front(edge)
                : Transform.flip(flipX: true, child: _back(edge));
            return Opacity(
              opacity: (calm ? _phase(t, 0, .4) : 1) * (1 - leave),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: Colors.black.withValues(alpha: .55 * enter),
                  ),
                  if (flash > 0)
                    ColoredBox(
                      color: const Color(0xFFFFE2A8).withValues(alpha: flash),
                    ),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.translate(
                          offset: Offset(dx, dy),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, .0015)
                              ..rotateY(flipY)
                              ..rotateZ(spin + (blue ? -tilt : tilt))
                              ..scaleByDouble(scale, scale, 1, 1),
                            child: ColorFiltered(
                              colorFilter: ColorFilter.matrix(_grey(grey)),
                              child: card,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: text,
                          child: Transform.translate(
                            offset: Offset(0, 14 * (1 - text)),
                            child: Container(
                              key: const ValueKey('helper-motion-message'),
                              constraints: const BoxConstraints(maxWidth: 340),
                              margin: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xF010192E),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: edge, width: 2),
                              ),
                              child: Text(
                                widget.message,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Colour to grey by [amount] (0 keeps the colours).
  static List<double> _grey(double amount) {
    final k = 1 - amount;
    const r = .3, g = .59, b = .11;
    return [
      r + (1 - r) * k, g - g * k, b - b * k, 0, 0, //
      r - r * k, g + (1 - g) * k, b - b * k, 0, 0, //
      r - r * k, g - g * k, b + (1 - b) * k, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  Widget _frame(Color edge, Widget child) => Container(
    width: 180,
    height: 236,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE9BD66), width: 3),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(edge, Colors.black, .35)!, const Color(0xFF10192E)],
      ),
      boxShadow: [BoxShadow(color: edge.withValues(alpha: .7), blurRadius: 24)],
    ),
    child: child,
  );

  Widget _front(Color edge) => _frame(
    edge,
    Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          widget.asset,
          width: 118,
          height: 118,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 6),
        Text(
          widget.title,
          style: const TextStyle(
            color: Color(0xFFFFE7A0),
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          widget.value,
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
      ],
    ),
  );

  Widget _back(Color edge) => _frame(
    edge,
    const Center(child: Text('💰', style: TextStyle(fontSize: 72))),
  );
}
