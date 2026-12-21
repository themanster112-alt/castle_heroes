import 'package:flutter/material.dart';

import 'castle_character.dart';
import 'motion.dart';
import 'player_profile.dart';
import 'race_game.dart';
import 'title_frame.dart';

/// The castle artwork: one neutral (black-banner) picture shown greyed out,
/// and blue / red versions of the exact same picture that reveal captured
/// pieces. The three files are pixel-aligned (941 x 1671).
abstract final class CastleArt {
  /// Blue (lane 0) and red (lane 1).
  static const teamColors = _teamColors;

  static const black = 'assets/backgrounds/castle_black.jpg';
  static const blue = 'assets/backgrounds/castle_blue.jpg';
  static const red = 'assets/backgrounds/castle_red.jpg';
  static const aspectRatio = 941 / 1671;

  /// Pieces of the LEFT half by stone number, as fractions of the picture.
  /// The right half mirrors them. Stones 1-3 are easy (ground floor), 4-9
  /// medium (walls, banners, gate arch), 10-14 hard (towers and roofs).
  static const leftPieces = <int, Rect>{
    1: Rect.fromLTRB(.00, .575, .16, .74), // outer tower base
    2: Rect.fromLTRB(.355, .56, .50, .73), // half of the gate
    3: Rect.fromLTRB(.16, .575, .29, .745), // torch
    4: Rect.fromLTRB(.345, .465, .50, .56), // gate arch
    5: Rect.fromLTRB(.03, .42, .16, .57), // tower banner
    6: Rect.fromLTRB(.36, .385, .50, .465), // window above the gate
    7: Rect.fromLTRB(.22, .385, .345, .51), // wall banner
    8: Rect.fromLTRB(.20, .30, .50, .385), // battlements
    9: Rect.fromLTRB(.03, .31, .20, .40), // tower window
    10: Rect.fromLTRB(.00, .24, .22, .30), // tower crown
    11: Rect.fromLTRB(.35, .16, .50, .29), // central tower window
    12: Rect.fromLTRB(.35, .02, .50, .16), // central tower roof
    13: Rect.fromLTRB(.23, .15, .32, .30), // small spire
    14: Rect.fromLTRB(.02, .07, .23, .24), // big tower and flag
  };

  static Rect mirror(Rect r) =>
      Rect.fromLTRB(1 - r.right, r.top, 1 - r.left, r.bottom);

  /// Solo plays the whole castle as 14 pieces: [left pieces, right pieces]
  /// per stone (the right ones mirror the left). Centre pieces join both
  /// halves; side pieces pair two neighbours on one side.
  static const _soloParts = <int, (List<int>, List<int>)>{
    1: ([1, 3], []), // left tower base and torch
    2: ([2], [2]), // the gate
    3: ([], [1, 3]), // right tower base and torch
    4: ([4], [4]), // gate arch
    5: ([5, 7], []), // left banners
    6: ([], [5, 7]), // right banners
    7: ([6], [6]), // window above the gate
    8: ([9, 10], []), // left tower top
    9: ([], [9, 10]), // right tower top
    10: ([8], [8]), // battlements
    11: ([13, 14], []), // left tower roof and spire
    12: ([], [13, 14]), // right tower roof and spire
    13: ([11], [11]), // central tower window
    14: ([12], [12]), // central tower roof
  };

  /// The picture areas of [stone] for [lane].
  static List<Rect> areas(int lane, int stone, {required bool solo}) {
    if (solo) {
      final (left, right) = _soloParts[stone]!;
      return [
        for (final n in left) leftPieces[n]!,
        for (final n in right) mirror(leftPieces[n]!),
      ];
    }
    final left = leftPieces[stone]!;
    return [lane == 0 ? left : mirror(left)];
  }

  /// Where a stone's marker sits: the middle of all its areas.
  static Rect bounds(List<Rect> areas) =>
      areas.reduce((a, b) => a.expandToInclude(b));

  static String teamArt(int lane) => lane == 0 ? blue : red;
}

const _levelColors = {
  1: Color(0xFF5BCB6B),
  2: Color(0xFFF2C14E),
  3: Color(0xFFEF5A4C),
};
const _teamColors = [Color(0xFF4A9BFF), Color(0xFFFF5A4E)];

/// The race board in castle mode: each player taps a piece of their half of
/// the castle to get a question of that piece's difficulty. Captured pieces
/// show the team's colours; wrong ones crack; the winner colours the castle.
class CastleBoard extends StatelessWidget {
  final RaceMatch game;
  final List<String> names;
  final List<CastleCharacter>? characters;
  final List<WarriorAge>? ages;
  final List<PlayerLook?>? looks;
  final bool enabled;
  final ValueChanged<int> onStone;

  /// Each player's helper icons, shown on the grass under their half.
  final List<Widget>? helpers;

  /// Shown in the sky at the top of the castle (whose turn it is).
  final Widget? banner;

  /// Shown on the stone path between the two players' cards (online: the
  /// emoji button).
  final Widget? center;

  /// False when the castle fills the screen width (no rounded corners).
  final bool rounded;
  const CastleBoard({
    super.key,
    required this.game,
    required this.names,
    required this.onStone,
    this.helpers,
    this.banner,
    this.center,
    this.rounded = true,
    this.characters,
    this.ages,
    this.looks,
    this.enabled = true,
    this.fadeTop = false,
  });

  /// The sky melts into what is above the board (the full-screen castle).
  final bool fadeTop;

  bool get _solo => names.length == 1;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: CastleArt.aspectRatio,
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        Rect scaled(Rect r) => Rect.fromLTRB(
          r.left * size.width,
          r.top * size.height,
          r.right * size.width,
          r.bottom * size.height,
        );
        final winner = game.finished ? game.resultWinner : null;
        return ClipRRect(
          key: const ValueKey('castle-board'),
          borderRadius: BorderRadius.circular(rounded ? 16 : 0),
          child: Stack(
            children: [
              Positioned.fill(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .07],
                    colors: [
                      fadeTop
                          ? const Color(0x00000000)
                          : const Color(0xFF000000),
                      const Color(0xFF000000),
                    ],
                  ).createShader(rect),
                  child: winner != null
                      ? Image.asset(
                          CastleArt.teamArt(winner),
                          fit: BoxFit.fill,
                          semanticLabel: '${names[winner]} احتلّ القلعة',
                        )
                      : ColorFiltered(
                          // Not yet captured: grey and slightly dark.
                          colorFilter: const ColorFilter.matrix([
                            .26, .26, .26, 0, 4, //
                            .26, .26, .26, 0, 4, //
                            .26, .26, .26, 0, 4, //
                            0, 0, 0, 1, 0,
                          ]),
                          child: Image.asset(
                            CastleArt.black,
                            fit: BoxFit.fill,
                            semanticLabel: 'القلعة',
                          ),
                        ),
                ),
              ),
              if (winner == null)
                for (var lane = 0; lane < names.length; lane++)
                  for (final entry in game.stoneResults[lane].entries)
                    for (final area in CastleArt.areas(
                      lane,
                      entry.key,
                      solo: _solo,
                    ))
                      entry.value
                          ? Positioned.fill(
                              child: ClipPath(
                                clipper: _AreaClipper(area),
                                child: Image.asset(
                                  CastleArt.teamArt(lane),
                                  fit: BoxFit.fill,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            )
                          : Positioned.fromRect(
                              rect: scaled(area),
                              child: const IgnorePointer(
                                child: CustomPaint(painter: _CrackPainter()),
                              ),
                            ),
              for (var lane = 0; lane < names.length; lane++)
                for (var stone = 1; stone <= RaceMatch.stationCount; stone++)
                  ..._piece(lane, stone, scaled, winner),
              if (banner case final banner?)
                Positioned(
                  top: 6,
                  left: 8,
                  right: 8,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xD910192E),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: raceGold),
                      ),
                      child: banner,
                    ),
                  ),
                ),
              if (center case final center?)
                Positioned.fromRect(
                  rect: scaled(const Rect.fromLTRB(.315, .80, .685, .985)),
                  child: FittedBox(fit: BoxFit.scaleDown, child: center),
                ),
              // Blue on the left grass, red on the right, under each half.
              for (var lane = 0; lane < names.length; lane++)
                Positioned.fromRect(
                  rect: scaled(
                    lane == 0
                        ? const Rect.fromLTRB(.01, .745, .31, .99)
                        : const Rect.fromLTRB(.69, .745, .99, .99),
                  ),
                  child: FittedBox(
                    alignment: lane == 0
                        ? Alignment.bottomLeft
                        : Alignment.bottomRight,
                    child: SizedBox(
                      width: 150,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PlayerCard(
                            game: game,
                            lane: lane,
                            name: names[lane],
                            character: characters?.elementAtOrNull(lane),
                            age: ages?.elementAtOrNull(lane),
                            look: looks?.elementAtOrNull(lane),
                          ),
                          if (helpers?.elementAtOrNull(lane) case final tools?)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: tools,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  List<Widget> _piece(
    int lane,
    int stone,
    Rect Function(Rect) scaled,
    int? winner,
  ) {
    if (!game.stoneInPlay(stone)) return const [];
    final level = game.levelOfStone(stone);
    final played = game.usedStones[lane].contains(stone);
    final myTurn =
        enabled &&
        winner == null &&
        lane == game.team &&
        game.current == null &&
        !game.finished;
    final open = myTurn && game.canChooseStone(stone);
    final locked = !played && !game.levelOpenFor(lane, level);
    final areas = CastleArt.areas(lane, stone, solo: _solo);
    return [
      for (final (i, area) in areas.indexed) ...[
        if (open)
          Positioned.fromRect(
            rect: scaled(area),
            child: GestureDetector(
              key: i == 0 ? ValueKey('castle-$lane-$stone') : null,
              behavior: HitTestBehavior.opaque,
              onTap: () => onStone(stone),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _levelColors[level]!.withValues(alpha: .7),
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
        // The points marker; it can be tapped too (on a stone of two
        // pieces it sits in the gap between them), with room around it.
        if (!played && winner == null && i == 0)
          Positioned(
            left: scaled(CastleArt.bounds(areas)).center.dx - 24,
            top: scaled(CastleArt.bounds(areas)).center.dy - 24,
            child: GestureDetector(
              key: open ? ValueKey('castle-marker-$lane-$stone') : null,
              behavior: HitTestBehavior.opaque,
              onTap: open ? () => onStone(stone) : null,
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: _Marker(
                  points: level * 10,
                  color: _levelColors[level]!,
                  locked: locked,
                  active: open,
                ),
              ),
            ),
          ),
        if (played && game.stoneResults[lane][stone] == true)
          Positioned.fromRect(
            rect: scaled(area),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: _teamColors[lane], width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
      ],
    ];
  }
}

/// Points of an unplayed piece: 10 / 20 / 30, or a lock until the level opens.
class _Marker extends StatelessWidget {
  final int points;
  final Color color;
  final bool locked, active;
  const _Marker({
    required this.points,
    required this.color,
    required this.locked,
    required this.active,
  });

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: active ? 1 : .7,
    child: Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: locked ? const Color(0xCC2A2F38) : color,
        shape: BoxShape.circle,
        border: Border.all(
          color: active ? Colors.white : Colors.black54,
          width: active ? 2.5 : 1.5,
        ),
        boxShadow: active
            ? [BoxShadow(color: color, blurRadius: 10, spreadRadius: 1)]
            : const [BoxShadow(color: Colors.black54, blurRadius: 4)],
      ),
      child: locked
          ? const Icon(Icons.lock, size: 15, color: Colors.white70)
          : Text(
              '$points',
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
    ),
  );
}

/// Name, score, picture and top badges of one player, on the grass.
class _PlayerCard extends StatelessWidget {
  final RaceMatch game;
  final int lane;
  final String name;
  final CastleCharacter? character;
  final WarriorAge? age;
  final PlayerLook? look;
  const _PlayerCard({
    this.age,
    required this.game,
    required this.lane,
    required this.name,
    this.character,
    this.look,
  });

  @override
  Widget build(BuildContext context) {
    final portrait = CharacterPortrait(
      character: character ?? CastleCharacter.forLane(lane),
      size: 54,
    );
    final active = game.team == lane && !game.finished;
    return Container(
      key: ValueKey('castle-player-$lane'),
      width: double.infinity,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xE610192E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _teamColors[lane], width: active ? 3 : 1.5),
        boxShadow: active
            ? [BoxShadow(color: _teamColors[lane], blurRadius: 10)]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (look?.rank case final rank?)
            TitledPortrait(
              key: ValueKey('castle-frame-$lane'),
              character: character ?? CastleCharacter.forLane(lane),
              rank: rank,
              size: 60,
              photoUrl: look?.photoUrl,
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: look?.photoUrl == null
                  ? portrait
                  : Image.network(
                      look!.photoUrl!,
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                      errorBuilder: (_, error, trace) => portrait,
                    ),
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                if (age != null)
                  Text(
                    age == WarriorAge.child ? 'صغار' : 'كبار',
                    key: ValueKey('castle-age-$lane'),
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                CountUp(
                  value: game.scores[lane],
                  suffix: ' نقطة',
                  style: const TextStyle(
                    fontSize: 13,
                    color: raceGold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if ((look?.badges ?? const []).isNotEmpty)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: BadgeStrip(badges: look!.badges, size: 15),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AreaClipper extends CustomClipper<Path> {
  final Rect area;
  const _AreaClipper(this.area);
  @override
  Path getClip(Size size) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          area.left * size.width,
          area.top * size.height,
          area.right * size.width,
          area.bottom * size.height,
        ),
        const Radius.circular(6),
      ),
    );
  @override
  bool shouldReclip(_AreaClipper old) => old.area != area;
}

/// A dark zig-zag crack over a piece answered wrongly.
class _CrackPainter extends CustomPainter {
  const _CrackPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x55000000),
    );
    final paint = Paint()
      ..color = const Color(0xE6101010)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * .2, size.height * .1)
      ..lineTo(size.width * .5, size.height * .42)
      ..lineTo(size.width * .38, size.height * .6)
      ..lineTo(size.width * .8, size.height * .92);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CrackPainter old) => false;
}
