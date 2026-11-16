import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'menu_audio.dart';

/// After a successful steal: the "سرقة الغنيمة" card rises from below while
/// spinning, lands facing the players, and the message appears under it.
/// It lies over whatever screen is showing (an overlay, not a route), lets
/// touches through, and leaves by itself after [LootStolenCard.length].
void showLootStolen(
  BuildContext context, {
  required String message,
  required int lane,
  required int points,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => LootStolenCard(
      message: message,
      lane: lane,
      points: points,
      onDone: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  unawaited(GameAudio.effect('steal'));
}

class LootStolenCard extends StatefulWidget {
  final String message;
  final int lane, points;
  final VoidCallback onDone;
  const LootStolenCard({
    super.key,
    required this.message,
    required this.lane,
    required this.points,
    required this.onDone,
  });

  static const length = Duration(milliseconds: 3600);

  @override
  State<LootStolenCard> createState() => _LootStolenCardState();
}

class _LootStolenCardState extends State<LootStolenCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: LootStolenCard.length,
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
    final blue = widget.lane == 0;
    final edge = blue ? const Color(0xFF4AA3FF) : const Color(0xFFFF5A5A);
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final t = _time.value * LootStolenCard.length.inMilliseconds / 1000;
            final enter = _phase(t, 0, .9, Curves.easeOutCubic);
            final leave = _phase(t, 3.1, 3.6);
            // Two full turns while rising, slowing to face the players.
            final turn = calm ? 0.0 : 4 * pi * (1 - enter);
            final rise = calm ? 0.0 : 320 * (1 - enter);
            final front = cos(turn) >= 0;
            final text = _phase(t, .8, 1.2);
            final pulse = calm ? 1.0 : 1 + .06 * sin(_phase(t, .9, 1.4) * pi);
            return Opacity(
              opacity: (calm ? _phase(t, 0, .4) : 1) * (1 - leave),
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .55 * enter),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.translate(
                        offset: Offset(0, rise),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0015)
                            ..rotateY(turn)
                            ..scaleByDouble(pulse, pulse, 1, 1),
                          child: front
                              ? _front(edge, blue)
                              : Transform.flip(flipX: true, child: _back(edge)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Opacity(
                        opacity: text,
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - text)),
                          child: Container(
                            key: const ValueKey('loot-stolen-message'),
                            constraints: const BoxConstraints(maxWidth: 340),
                            margin: const EdgeInsets.symmetric(horizontal: 20),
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
              ),
            );
          },
        ),
      ),
    );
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

  Widget _front(Color edge, bool blue) => _frame(
    edge,
    Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          'assets/helpers/loot_${blue ? 'blue' : 'red'}.png',
          width: 118,
          height: 118,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 6),
        const Text(
          'سرقة الغنيمة',
          style: TextStyle(
            color: Color(0xFFFFE7A0),
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          '‎+${widget.points}‏ نقطة',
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
