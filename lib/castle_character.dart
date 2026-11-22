import 'package:flutter/material.dart';

import 'player_profile.dart';

/// The hero of the castle, as a boy or a girl, in the dress of each title:
/// the guards are open to everyone, the others open with the journey stars.
/// The first four keep their numbers (saved profiles and online rooms use
/// them); archer, scholar and scout now only appear on the memory cards.
enum CastleCharacter {
  guardian('حارس القلعة', 'guardian', 0, girl: false),
  archer('رامية السهام', 'archer', 0, girl: true, retired: true),
  scholar('حكيم القلعة', 'scholar', 0, girl: false, retired: true),
  scout('كشّافة القلعة', 'scout', 0, girl: true, retired: true),
  guardianGirl('حارسة القلعة', 'guardian_girl', 0, girl: true),
  knight('فارس القلعة', 'knight', 1, girl: false),
  knightGirl('فارسة القلعة', 'knight_girl', 1, girl: true),
  prince('أمير القلعة', 'prince', 3, girl: false),
  princess('أميرة القلعة', 'princess', 3, girl: true),
  king('ملك القلعة', 'king', 4, girl: false),
  queen('ملكة القلعة', 'queen', 4, girl: true),
  commander('قائد القلعة', 'commander', 2, girl: false),
  commanderGirl('قائدة القلعة', 'commander_girl', 2, girl: true);

  const CastleCharacter(
    this.label,
    this.fileName,
    this.rank, {
    required this.girl,
    this.retired = false,
  });
  final String label, fileName;

  /// The journey rank (title) that opens the character.
  final int rank;
  final bool girl, retired;
  String get asset => 'assets/characters/$fileName.png';

  /// The characters a player can choose, boy then girl for each title.
  static List<CastleCharacter> get heroes => [
    for (var rank = 0; rank <= 4; rank++)
      for (final c in values)
        if (!c.retired && c.rank == rank) c,
  ];

  /// The default of each lane in a match: a boy, then a girl.
  static CastleCharacter forLane(int lane) =>
      lane.isEven ? guardian : guardianGirl;

  /// Stars the journey needs to open the character.
  int get stars => journeyTitles[journeyTitles.length - 1 - rank].$1;

  bool openWith(int journeyStars) => journeyStars >= stars;

  /// A saved retired character becomes the guard (boy or girl).
  CastleCharacter get current => !retired
      ? this
      : girl
      ? guardianGirl
      : guardian;

  /// Online rooms only take the first four numbers: the guard of the same
  /// kind stands in for the newer characters on older apps.
  int get onlineIndex => index < 4 ? index : (girl ? archer.index : 0);
}

class CharacterPortrait extends StatelessWidget {
  final CastleCharacter character;
  final double size;
  const CharacterPortrait({super.key, required this.character, this.size = 90});

  @override
  Widget build(BuildContext context) => Image.asset(
    character.asset,
    width: size,
    height: size,
    fit: BoxFit.contain,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
    semanticLabel: character.label,
    filterQuality: FilterQuality.medium,
  );
}

/// The heroes two by two (boy and girl of each title); the ones the stars
/// have not opened yet show a lock and the stars they need.
class CharacterPicker extends StatelessWidget {
  final CastleCharacter selected;
  final ValueChanged<CastleCharacter> onChanged;
  final Color accent;
  final int journeyStars;
  const CharacterPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.accent = const Color(0xFFE9BD66),
    this.journeyStars = 0,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'اختر شخصيتك',
        style: TextStyle(
          color: Color(0xFFE9BD66),
          fontFamily: 'Amiri',
          fontWeight: FontWeight.bold,
          fontSize: 21,
        ),
      ),
      const Text(
        'كل لقب جديد في رحلة الممالك يفتح شخصيتين.',
        style: TextStyle(color: Colors.white70, fontSize: 13),
      ),
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, box) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final character in CastleCharacter.heroes)
              SizedBox(
                width: (box.maxWidth - 8) / 2,
                child: _tile(context, character),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _tile(BuildContext context, CastleCharacter character) {
    final open = character.openWith(journeyStars);
    final chosen = character == selected;
    return Semantics(
      selected: chosen,
      button: true,
      label: character.label,
      child: InkWell(
        key: ValueKey('character-${character.name}'),
        onTap: open
            ? () => onChanged(character)
            : () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  content: Text(
                    '🔒 ${character.label} تُفتح عند ${character.stars} نجمة '
                    'في رحلة الممالك، ومعك $journeyStars.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: chosen ? accent.withValues(alpha: .18) : Colors.black26,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: chosen ? accent : Colors.white24,
              width: chosen ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: open ? 1 : .35,
                    child: ColorFiltered(
                      colorFilter: open
                          ? const ColorFilter.mode(
                              Colors.transparent,
                              BlendMode.dst,
                            )
                          : const ColorFilter.mode(
                              Colors.grey,
                              BlendMode.saturation,
                            ),
                      child: CharacterPortrait(character: character),
                    ),
                  ),
                  if (!open) const Text('🔒', style: TextStyle(fontSize: 34)),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (chosen) Icon(Icons.check_circle, color: accent, size: 16),
                  Flexible(
                    child: Text(
                      open ? character.label : '${character.stars} ⭐',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: chosen ? accent : Colors.white,
                        fontFamily: 'Amiri',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The heroes in a sheet; returns the tapped one (null if closed).
Future<CastleCharacter?> showCharacterSheet(
  BuildContext context,
  CastleCharacter selected,
) async {
  final stars = (await ProfileStore.load()).stats.journeyStars;
  if (!context.mounted) return null;
  return showModalBottomSheet<CastleCharacter>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xF010192E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: CharacterPicker(
          key: const ValueKey('character-sheet'),
          selected: selected,
          journeyStars: stars,
          onChanged: (character) => Navigator.pop(context, character),
        ),
      ),
    ),
  );
}
