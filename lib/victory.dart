import 'dart:math';

import 'package:flutter/material.dart';

import 'castle_board.dart';
import 'castle_character.dart';
import 'player_profile.dart';
import 'race_game.dart';
import 'title_frame.dart';

/// The end of a castle match, across the whole screen: the castle in the
/// winner's colours with fireworks and the champion's portrait under a crown,
/// then the side-by-side report on the castle itself. Draws and a solo castle that held get their own words.
/// Said to the player who surrendered, and to the one who received the castle.
const surrenderComfort =
    'قد تخسر معركة، لكنك لم تخسر الحرب. ستفوز في المرات المقبلة 💪';
const surrenderPraise =
    'لقد استسلم خصمك وأعطاك مفاتيح القلعة 🗝️ يبدو أنك قوي جدًا!';

class VictoryPanel extends StatelessWidget {
  final RaceMatch game;
  final List<String> names;
  final List<CastleCharacter>? characters;
  final List<PlayerLook?>? looks;

  /// Online: this device's lane, marked "(أنت)".
  final int? myLane;
  final VoidCallback? onRematch;
  final VoidCallback onHome;

  /// Online: "انضم للمباراة الثانية" when the opponent already asked, and a
  /// line saying so.
  final String rematchLabel;
  final String? rematchNote;

  const VictoryPanel({
    super.key,
    required this.game,
    required this.names,
    required this.onHome,
    this.characters,
    this.looks,
    this.myLane,
    this.onRematch,
    this.rematchLabel = 'مباراة ثانية',
    this.rematchNote,
    this.extra,
  });

  bool get _solo => names.length == 1;
  int? get _winner => game.resultWinner;

  CastleCharacter _character(int lane) =>
      characters?.elementAtOrNull(lane) ?? CastleCharacter.forLane(lane);

  Widget _portrait(int lane, double size) {
    final portrait = CharacterPortrait(character: _character(lane), size: size);
    final photo = looks?.elementAtOrNull(lane)?.photoUrl;
    if (photo == null) return portrait;
    return ClipOval(
      child: Image.network(
        photo,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, error, trace) => portrait,
      ),
    );
  }

  /// A lane's small picture, in the frame of its title when it has one.
  Widget _lanePortrait(int lane) {
    final look = looks?.elementAtOrNull(lane);
    final rank = look?.rank;
    if (rank == null) return _portrait(lane, 48);
    return TitledPortrait(
      character: _character(lane),
      rank: rank,
      // Alone on the report, the frame can be bigger.
      size: _solo ? 96 : 70,
      photoUrl: look?.photoUrl,
    );
  }

  String get _title {
    final winner = _winner;
    if (_solo) {
      return winner == null
          ? 'القلعة صمدت هذه المرة!'
          : 'بطل القلعة هو ${names[0]}! 🏆';
    }
    if (game.incomplete) return 'مباراة غير مكتملة ⏳';
    if (winner == null) return 'تعادل! ⚔️';
    return 'بطل القلعة هو ${names[winner]}! 🏆';
  }

  String get _subtitle {
    final winner = _winner;
    if (_solo) {
      final points = game.scores[0];
      return winner == null
          ? 'جمعت $points نقطة، وتحتاج ${game.soloWin} لتحتلها. حاول مجددًا!'
          : 'جمعت $points نقطة، والقلعة كلها صارت بألوانك.';
    }
    if (game.incomplete) {
      return 'انتهت مهلة اختيار القطعة قبل اكتمال المباراة. لا فائز ولا أوسمة.';
    }
    if (game.forfeited) {
      return 'فاز لأن الخصم لم يختر قطعة في الوقت. لا أوسمة في هذه المباراة.';
    }
    if (game.surrenderedBy case final loser?) {
      if (myLane == loser) return surrenderComfort;
      if (myLane != null) return surrenderPraise;
      return 'استسلم ${names[loser]} وسلّم مفاتيح القلعة لـ${names[1 - loser]} 🗝️ يبدو أنه قوي جدًا!';
    }
    if (winner == null) return 'النقاط متساوية، فبقيت القلعة محايدة.';
    final gap = (game.scores[0] - game.scores[1]).abs();
    return 'فاز بفارق $gap نقطة، وصارت القلعة كلها بألوانه.';
  }

  /// Shown after the celebration (online: the quick reactions).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final winner = _winner;
    final color = winner == null
        ? raceGold
        : CastleArt.teamColors[winner % CastleArt.teamColors.length];
    final calm = MediaQuery.disableAnimationsOf(context);
    // A win is celebrated first (fireworks over the castle); the champion's
    // name and the report come after it.
    final party = winner != null && !calm ? 5000 : 0;
    final celebration = Column(
      children: [
        const SizedBox(height: 58),
        _Pop(
          calm: calm,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xCC10192E),
                  border: Border.all(color: color, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: .7),
                      blurRadius: 28,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: winner == null && !_solo
                    ? const SizedBox(
                        width: 104,
                        height: 104,
                        child: Center(
                          child: Text('⚔️', style: TextStyle(fontSize: 60)),
                        ),
                      )
                    : _portrait(winner ?? 0, 104),
              ),
              if (winner != null)
                // Sits on the ring of the picture, clear of the head inside.
                const Positioned(
                  top: -50,
                  child: Text(
                    '👑',
                    style: TextStyle(fontSize: 44, height: 1.1),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: raceGold,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(color: Colors.black, blurRadius: 10)],
          ),
        ),
        Text(
          _subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            color: Colors.white,
            shadows: [Shadow(color: Colors.black, blurRadius: 6)],
          ),
        ),
      ],
    );
    // The match report, on the castle too, once the celebration had its
    // moment.
    final report = _Reveal(
      calm: calm,
      wait: party + 2200,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A journey stage: its stars and the way on come first.
          if (extra case final extra?) ...[extra, const SizedBox(height: 10)],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            textDirection:
                TextDirection.ltr, // blue on the left, as on the castle
            children: [
              for (var lane = 0; lane < names.length; lane++) ...[
                if (lane > 0) const SizedBox(width: 10),
                Expanded(
                  child: _PlayerResult(panel: this, lane: lane),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          if (rematchNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                rematchNote!,
                key: const ValueKey('victory-rematch-note'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: raceGold,
                  fontSize: 18,
                  shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                ),
              ),
            ),
          if (onRematch != null)
            FilledButton.icon(
              key: const ValueKey('victory-rematch'),
              onPressed: onRematch,
              style: FilledButton.styleFrom(
                backgroundColor: raceGold,
                foregroundColor: const Color(0xFF21170D),
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              icon: const Icon(Icons.replay),
              label: Text(rematchLabel),
            ),
          if (extra == null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('victory-home'),
              onPressed: onHome,
              style: OutlinedButton.styleFrom(
                foregroundColor: raceGold,
                backgroundColor: const Color(0x9910192E),
                side: const BorderSide(color: raceGold),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: const Icon(Icons.home),
              label: const Text(
                'القائمة الرئيسية',
                style: TextStyle(fontSize: 18),
              ),
            ),
          ],
        ],
      ),
    );
    return Stack(
      key: const ValueKey('victory'),
      fit: StackFit.expand,
      children: [
        // The whole castle across the screen, in the winner's colours.
        winner == null
            ? ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  .3, .3, .3, 0, 0, //
                  .3, .3, .3, 0, 0, //
                  .3, .3, .3, 0, 0, //
                  0, 0, 0, 1, 0,
                ]),
                child: Image.asset(
                  CastleArt.black,
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                ),
              )
            : Image.asset(
                CastleArt.teamArt(_solo ? 0 : winner),
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
              ),
        // Darker low down, where the report sits.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .3, 1],
              colors: [
                Color(0x66000000),
                Colors.transparent,
                Color(0xE60E1626),
              ],
            ),
          ),
        ),
        if (winner != null && !calm)
          Positioned.fill(child: _Fireworks(color: color)),
        if (party > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: party),
                builder: (context, t, child) => Opacity(
                  opacity: t < .85 ? 1 : (1 - t) / .15,
                  child: Transform.scale(
                    scale: 1 + .12 * sin(t * 10 * pi),
                    child: child,
                  ),
                ),
                child: const Align(
                  alignment: Alignment(0, -.55),
                  child: Text(
                    '🎉',
                    key: ValueKey('victory-party'),
                    style: TextStyle(fontSize: 96),
                  ),
                ),
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          party == 0
                              ? celebration
                              : _Reveal(
                                  calm: calm,
                                  wait: party,
                                  child: celebration,
                                ),
                          const SizedBox(height: 20),
                          report,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fades the report in from below after the celebration.
class _Reveal extends StatelessWidget {
  final Widget child;
  final bool calm;

  /// Milliseconds before the child starts to appear.
  final int wait;
  const _Reveal({required this.child, required this.calm, this.wait = 2200});

  static const _show = 700;
  int get _wait => wait;

  @override
  Widget build(BuildContext context) => calm
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: _wait + _show),
          curve: Interval(
            _wait / (_wait + _show),
            1,
            curve: Curves.easeOutCubic,
          ),
          builder: (context, t, child) => IgnorePointer(
            ignoring: t < .5,
            child: Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 40 * (1 - t)),
                child: child,
              ),
            ),
          ),
          child: child,
        );
}

class _PlayerResult extends StatelessWidget {
  final VictoryPanel panel;
  final int lane;
  const _PlayerResult({required this.panel, required this.lane});

  @override
  Widget build(BuildContext context) {
    final game = panel.game;
    final color = CastleArt.teamColors[lane % CastleArt.teamColors.length];
    final won = panel._winner == lane;
    final captured = game.stoneResults[lane].values.where((v) => v).length;
    final me = panel.myLane == lane ? ' (أنت)' : '';
    return Container(
      key: ValueKey('victory-player-$lane'),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xD9151F33),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: won ? 3 : 1.5),
        boxShadow: won
            ? [BoxShadow(color: color.withValues(alpha: .5), blurRadius: 16)]
            : null,
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              panel._lanePortrait(lane),
              if (won) const Text(' 👑', style: TextStyle(fontSize: 22)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${panel.names[lane]}$me',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: game.scores[lane].toDouble()),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 1400),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => Text(
              '${value.round()}',
              style: const TextStyle(
                color: raceGold,
                fontSize: 40,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
          ),
          const Text('نقطة', style: TextStyle(color: Colors.white70)),
          const Divider(color: Colors.white24, height: 16),
          _stat('🧱', 'قطع محتلّة', '$captured / ${RaceMatch.stationCount}'),
          _stat('✅', 'إجابات صحيحة', '${game.correctAnswers[lane]}'),
          _stat('❌', 'إجابات خاطئة', '${game.wrongAnswers[lane]}'),
          _stat('⏰', 'انتهى الوقت', '${game.timedOutAnswers[lane]}'),
          _stat('🔥', 'أطول سلسلة', '${game.bestStreak[lane]}'),
        ],
      ),
    );
  }

  Widget _stat(String icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

/// Grows in with a little bounce.
class _Pop extends StatelessWidget {
  final Widget child;
  final bool calm;
  const _Pop({required this.child, required this.calm});

  @override
  Widget build(BuildContext context) => calm
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: .3, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.elasticOut,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: child,
        );
}

/// Fireworks bursting over the castle and stars twinkling in the sky, for a
/// few seconds (it ends, so it never keeps the device busy).
class _Fireworks extends StatefulWidget {
  final Color color;
  const _Fireworks({required this.color});

  @override
  State<_Fireworks> createState() => _FireworksState();
}

class _FireworksState extends State<_Fireworks>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..forward();

  // Each burst: where (fractions of the box), when it starts (0-1 of the
  // animation) and its colour (0 team, 1 gold, 2 white).
  final _bursts = List.generate(9, (i) {
    final random = Random(i * 104729 + 11);
    return (
      x: .15 + random.nextDouble() * .7,
      y: .08 + random.nextDouble() * .3,
      start: i / 9 * .75,
      tone: i % 3,
    );
  });
  final _stars = List.generate(18, (i) {
    final random = Random(i * 7919 + 3);
    return (
      x: random.nextDouble(),
      y: random.nextDouble() * .45,
      phase: random.nextDouble() * 2 * pi,
      size: 4 + random.nextDouble() * 6,
    );
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _FireworksPainter(
          bursts: _bursts,
          stars: _stars,
          t: _controller.value,
          color: widget.color,
        ),
      ),
    ),
  );
}

class _FireworksPainter extends CustomPainter {
  final List<({double x, double y, double start, int tone})> bursts;
  final List<({double x, double y, double phase, double size})> stars;
  final double t;
  final Color color;
  _FireworksPainter({
    required this.bursts,
    required this.stars,
    required this.t,
    required this.color,
  });

  static const _burstLength = .22;
  static const _sparks = 26;

  @override
  void paint(Canvas canvas, Size size) {
    // Stars: four-pointed, gently pulsing; they fade out at the very end.
    final fade = t > .9 ? (1 - t) * 10 : 1.0;
    for (final star in stars) {
      final glow = (.5 + .5 * sin(star.phase + t * 40)) * fade;
      _star(
        canvas,
        Offset(star.x * size.width, star.y * size.height),
        star.size * (.7 + .3 * glow),
        Colors.white.withValues(alpha: glow),
      );
    }
    // Bursts: sparks fly out, fall a little and fade.
    final colours = [color, raceGold, Colors.white];
    for (final burst in bursts) {
      final local = (t - burst.start) / _burstLength;
      if (local <= 0 || local >= 1) continue;
      final centre = Offset(burst.x * size.width, burst.y * size.height);
      final radius = size.width * .2 * Curves.easeOutCubic.transform(local);
      final paint = Paint()
        ..color = colours[burst.tone].withValues(alpha: 1 - local)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3;
      for (var i = 0; i < _sparks; i++) {
        final angle = i / _sparks * 2 * pi;
        final drop = Offset(0, local * local * 30);
        final tip = centre + Offset(cos(angle), sin(angle)) * radius + drop;
        final tail =
            centre + Offset(cos(angle), sin(angle)) * radius * .75 + drop;
        canvas.drawLine(tail, tip, paint);
      }
      if (local < .25) {
        canvas.drawCircle(
          centre,
          10 * (1 - local * 4),
          Paint()..color = Colors.white.withValues(alpha: 1 - local * 4),
        );
      }
    }
  }

  void _star(Canvas canvas, Offset c, double r, Color colour) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_FireworksPainter old) => old.t != t;
}
