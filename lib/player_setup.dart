import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'castle_character.dart';

const _setupGold = Color(0xFFE9BD66);

class PlayerSetupBackdrop extends StatelessWidget {
  final List<Widget> children;

  /// A bar that stays under the scrolling form (e.g. the start button).
  final Widget? bottom;
  const PlayerSetupBackdrop({super.key, required this.children, this.bottom});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        // The khaki castle of the title screen, softened so forms stay clear.
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: Image.asset(
            'assets/backgrounds/intro.jpg',
            fit: BoxFit.cover,
            alignment: const Alignment(0, .4),
            excludeFromSemantics: true,
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66071018), Color(0x99071018)],
            ),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextButton.icon(
                    key: const ValueKey('setup-back'),
                    onPressed: () => Navigator.maybePop(context),
                    icon: const BackButtonIcon(),
                    label: const Text('العودة لاختيار نوع اللعب'),
                    style: TextButton.styleFrom(
                      foregroundColor: _setupGold,
                      backgroundColor: const Color(0xCC09141C),
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 28,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: constraints.maxHeight > 700 ? 56 : 8,
                            ),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (bottom case final bar?)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  color: const Color(0xE609141C),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: bar,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class WarriorSetupCard extends StatelessWidget {
  final String title;
  final Color accent;
  final TextEditingController controller;
  final bool young, veteran;
  final ValueChanged<bool> onYoungChanged, onVeteranChanged;

  /// Null hides the picker: the player's character is chosen once in
  /// "ملفي الشخصي".
  final CastleCharacter? character;
  final ValueChanged<CastleCharacter>? onCharacterChanged;
  const WarriorSetupCard({
    super.key,
    required this.title,
    this.accent = _setupGold,
    required this.controller,
    required this.young,
    required this.veteran,
    required this.onYoungChanged,
    required this.onVeteranChanged,
    this.character,
    this.onCharacterChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 20),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xE51A2830), Color(0xD909141C)],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accent.withValues(alpha: .65)),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 20, offset: Offset(0, 8)),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.shield_outlined, color: accent, size: 27),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  shadows: const [
                    Shadow(
                      color: Colors.black87,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
            if (character case final chosen?)
              _CharacterSlot(
                character: chosen,
                accent: accent,
                onChanged: onCharacterChanged ?? (_) {},
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: controller,
          maxLength: 20,
          textAlign: TextAlign.right,
          textDirection: TextDirection.rtl,
          textInputAction: TextInputAction.done,
          style: const TextStyle(color: Color(0xFFFFF0D3), fontSize: 18),
          cursorColor: accent,
          decoration: InputDecoration(
            labelText: 'اسم المحارب',
            hintText: 'اكتب الاسم',
            counterText: '',
            labelStyle: TextStyle(
              color: accent,
              fontFamily: 'Amiri',
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0x99071017),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: accent.withValues(alpha: .35)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: accent, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'الفئة العمرية',
          style: TextStyle(
            fontFamily: 'Amiri',
            color: _setupGold,
            fontWeight: FontWeight.w700,
            fontSize: 21,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ageChoice(
                'young',
                '🧒',
                'محارب صغير',
                'حتى 12 سنة',
                young,
                onYoungChanged,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ageChoice(
                'veteran',
                '🧑',
                'محارب كبير',
                'من 13 سنة',
                veteran,
                onVeteranChanged,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  /// One of the two age cards; tapping it chooses it (and clears the other).
  Widget _ageChoice(
    String id,
    String emoji,
    String label,
    String ages,
    bool selected,
    ValueChanged<bool> onChanged,
  ) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      key: ValueKey('age-$id'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(true),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: .2)
              : const Color(0x55050E15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : accent.withValues(alpha: .25),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Text(emoji, style: const TextStyle(fontSize: 34)),
                if (selected)
                  PositionedDirectional(
                    top: -4,
                    end: -14,
                    child: Icon(Icons.check_circle, color: accent, size: 20),
                  ),
              ],
            ),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: selected ? accent : const Color(0xFFE4D8BF),
              ),
            ),
            Text(
              ages,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The chosen character in a small box; tapping it opens the characters.
class _CharacterSlot extends StatelessWidget {
  final CastleCharacter character;
  final Color accent;
  final ValueChanged<CastleCharacter> onChanged;
  const _CharacterSlot({
    required this.character,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'غيّر الشخصية',
    child: InkWell(
      key: const ValueKey('character-slot'),
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final chosen = await showCharacterSheet(context, character);
        if (chosen != null) onChanged(chosen);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: .7)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CharacterPortrait(character: character, size: 58),
                PositionedDirectional(
                  bottom: -2,
                  end: -6,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: accent,
                    child: const Icon(
                      Icons.swap_horiz,
                      size: 14,
                      color: Color(0xFF21170D),
                    ),
                  ),
                ),
              ],
            ),
            Text(
              character.label,
              style: TextStyle(fontSize: 11, color: accent),
            ),
          ],
        ),
      ),
    ),
  );
}
