import 'package:flutter/material.dart';

import 'castle_character.dart';
import 'player_profile.dart';

/// The frame of each journey rank (0 حارس … 4 ملك) and where its round hole
/// is, as fractions of the frame picture: centre x, centre y, radius.
const rankFrames = [
  ('guard', .5, .487, .307),
  ('knight', .5, .498, .275),
  ('commander', .499, .491, .287),
  ('prince', .498, .479, .291),
  ('king', .499, .495, .271),
];

/// The rank travels online inside the badges list as `rank_N` (the room
/// rules only allow known player fields; older apps just skip the unknown id).
const _rankPrefix = 'rank_';

/// The chosen hero rides along the same way (rooms take only the first
/// four character numbers).
const _lookPrefix = 'look_';
List<String> withRank(
  List<String> badges,
  int rank, {
  CastleCharacter? character,
}) => [
  ...badges.take(character == null ? 11 : 10),
  '$_rankPrefix$rank',
  if (character != null) '$_lookPrefix${character.name}',
];

CastleCharacter? lookIn(List<String> badges) {
  for (final id in badges) {
    if (id.startsWith(_lookPrefix)) {
      final name = id.substring(_lookPrefix.length);
      return CastleCharacter.values.where((c) => c.name == name).firstOrNull;
    }
  }
  return null;
}

int? rankIn(List<String> badges) {
  for (final id in badges) {
    if (id.startsWith(_rankPrefix)) {
      final rank = int.tryParse(id.substring(_rankPrefix.length));
      if (rank != null && rank >= 0 && rank < rankFrames.length) return rank;
    }
  }
  return null;
}

List<String> withoutRank(List<String> badges) => [
  for (final id in badges)
    if (!id.startsWith(_rankPrefix) && !id.startsWith(_lookPrefix)) id,
];

/// The character's head and shoulders, or the Google photo, inside the frame
/// of the rank, with the title written under it.
class TitledPortrait extends StatelessWidget {
  final CastleCharacter character;
  final int rank;
  final double size;
  final String? photoUrl;
  final bool showTitle;
  const TitledPortrait({
    super.key,
    required this.character,
    required this.rank,
    required this.size,
    this.photoUrl,
    this.showTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final (file, cx, cy, r) = rankFrames[rank.clamp(0, rankFrames.length - 1)];
    // A little wider than the hole so the ring covers the picture's edge.
    final diameter = size * r * 2.08;
    // Head and shoulders: the full figure, enlarged, with the face (about
    // 0.175 of the picture's width down from its top in every hero
    // picture) in the middle of the hole, clear of the frame's ring.
    const zoom = 1.6;
    final width = diameter * zoom;
    final figure = Image.asset(
      character.asset,
      width: width,
      fit: BoxFit.fitWidth,
      alignment: Alignment.topCenter,
      cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
      filterQuality: FilterQuality.medium,
    );
    final picture = photoUrl == null
        ? Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: (diameter - width) / 2,
                top: diameter * .48 - width * .175,
                width: width,
                child: figure,
              ),
            ],
          )
        : Image.network(
            photoUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, error, trace) => figure,
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: size,
          child: Stack(
            children: [
              Positioned(
                left: size * cx - diameter / 2,
                top: size * cy - diameter / 2,
                width: diameter,
                height: diameter,
                child: ClipOval(
                  child: ColoredBox(
                    color: const Color(0xFF1A1410),
                    child: picture,
                  ),
                ),
              ),
              Positioned.fill(
                child: Image.asset(
                  'assets/frames/$file.png',
                  cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ],
          ),
        ),
        if (showTitle)
          Text(
            rankTitle(rank),
            key: const ValueKey('rank-title'),
            maxLines: 1,
            style: TextStyle(
              fontSize: (size * .15).clamp(10, 17).toDouble(),
              height: 1.1,
              fontWeight: FontWeight.bold,
              color: rank >= 3 ? const Color(0xFFFFD36B) : Colors.white,
              shadows: const [Shadow(blurRadius: 3)],
            ),
          ),
      ],
    );
  }
}
