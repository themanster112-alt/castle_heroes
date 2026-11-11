import 'dart:async';

import 'package:flutter/material.dart';

import 'race_game.dart';
import 'menu_audio.dart';
import 'player_setup.dart';
import 'castle_character.dart';
import 'online_screen.dart';
import 'game_information.dart';
import 'player_profile.dart';
import 'profile_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MenuAudio.initialize();
  runApp(const CastleHeroesApp());
}

const gold = Color(0xFFE9BD66);
const navy = Color(0xFF10192E);

class CastleHeroesApp extends StatelessWidget {
  const CastleHeroesApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '$gameNameArabic | $gameNameEnglish',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: navy,
      colorScheme: ColorScheme.fromSeed(
        seedColor: gold,
        brightness: Brightness.dark,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: navy,
          minimumSize: const Size(double.infinity, 56),
        ),
      ),
      useMaterial3: true,
    ),
    builder: (_, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: const IntroScreen(),
  );
}

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/backgrounds/intro.png',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99090E0E), Color(0x99090E0E)],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Image.asset(
            'assets/backgrounds/intro.png',
            fit: BoxFit.contain,
            semanticLabel: 'أبطال القلعة',
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
              child: Column(
                children: [
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: FantasyButton(
                      label: 'ابدأ التحدي',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const ModeSelectionScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: FantasyButton(
                      label: 'ملفي والأوسمة',
                      icon: Icons.military_tech,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const ProfileScreen(),
                        ),
                      ),
                    ),
                  ),
                  const Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      GameInformationButton(),
                      GameInformationButton(privacy: true),
                      ImageCreditsButton(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class ModeSelectionScreen extends StatelessWidget {
  const ModeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/backgrounds/mode_selection.png',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99090E0E), Color(0x99090E0E)],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Image.asset(
            'assets/backgrounds/mode_selection.png',
            fit: BoxFit.contain,
            semanticLabel: 'اختر طريقة اللعب',
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
              child: Column(
                children: [
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: FantasyButton(
                      label: 'اللعب فردي',
                      icon: Icons.person,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const WarriorSetupScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: FantasyButton(
                      label: 'تحدي 1×1',
                      icon: Icons.groups,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const TeamSetupScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class WarriorSetupScreen extends StatefulWidget {
  const WarriorSetupScreen({super.key});

  @override
  State<WarriorSetupScreen> createState() => _WarriorSetupScreenState();
}

class _WarriorSetupScreenState extends State<WarriorSetupScreen> {
  final _nameController = TextEditingController();
  bool _youngWarrior = false;
  bool _veteranWarrior = false;
  CastleCharacter _character = CastleCharacter.guardian;

  @override
  void initState() {
    super.initState();
    ProfileStore.load().then((profile) {
      if (!mounted || !profile.isSet) return;
      setState(() {
        _nameController.text = profile.name;
        _youngWarrior = profile.age == WarriorAge.child;
        _veteranWarrior = profile.age == WarriorAge.adult;
        _character = profile.character;
      });
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _start() {
    final name = _nameController.text.trim();
    if (name.isEmpty || (!_youngWarrior && !_veteranWarrior)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اكتب اسم المحارب واختر فئته العمرية للمتابعة.'),
        ),
      );
      return;
    }
    ProfileStore.adopt(
      name,
      _youngWarrior ? WarriorAge.child : WarriorAge.adult,
      _character,
    );
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CastleRaceScreen(
          names: [name],
          ages: [_youngWarrior ? WarriorAge.child : WarriorAge.adult],
          characters: [_character],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PlayerSetupBackdrop(
    children: [
      WarriorSetupCard(
        title: 'المحارب المنفرد',
        controller: _nameController,
        young: _youngWarrior,
        veteran: _veteranWarrior,
        character: _character,
        onCharacterChanged: (value) => setState(() => _character = value),
        onYoungChanged: (value) => setState(() {
          _youngWarrior = value;
          if (value) _veteranWarrior = false;
        }),
        onVeteranChanged: (value) => setState(() {
          _veteranWarrior = value;
          if (value) _youngWarrior = false;
        }),
      ),
      Center(
        child: FantasyButton(label: 'ابدأ', onPressed: _start),
      ),
    ],
  );
}

class TeamSetupScreen extends StatefulWidget {
  const TeamSetupScreen({super.key});

  @override
  State<TeamSetupScreen> createState() => _TeamSetupScreenState();
}

class _TeamSetupScreenState extends State<TeamSetupScreen> {
  final _redNameController = TextEditingController();
  final _blueNameController = TextEditingController();
  bool _redYoung = false;
  bool _redVeteran = false;
  bool _blueYoung = false;
  bool _blueVeteran = false;
  CastleCharacter _redCharacter = CastleCharacter.guardian;
  CastleCharacter _blueCharacter = CastleCharacter.archer;

  @override
  void initState() {
    super.initState();
    ProfileStore.load().then((profile) {
      if (!mounted || !profile.isSet) return;
      setState(() {
        _redNameController.text = profile.name;
        _redYoung = profile.age == WarriorAge.child;
        _redVeteran = profile.age == WarriorAge.adult;
        _redCharacter = profile.character;
      });
    });
  }

  @override
  void dispose() {
    _redNameController.dispose();
    _blueNameController.dispose();
    super.dispose();
  }

  void _startTeams() {
    if (_redNameController.text.trim().isEmpty ||
        _blueNameController.text.trim().isEmpty ||
        (!_redYoung && !_redVeteran) ||
        (!_blueYoung && !_blueVeteran)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل اسم كل فريق واختر الفئة العمرية لكليهما.'),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CastleRaceScreen(
          names: [
            _redNameController.text.trim(),
            _blueNameController.text.trim(),
          ],
          ages: [
            _redYoung ? WarriorAge.child : WarriorAge.adult,
            _blueYoung ? WarriorAge.child : WarriorAge.adult,
          ],
          characters: [_redCharacter, _blueCharacter],
        ),
      ),
    );
  }

  void _openRoomEntry() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const OnlineEntryScreen(join: true),
      ),
    );
  }

  void _openRoomCreation() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const OnlineEntryScreen(join: false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PlayerSetupBackdrop(
    children: [
      WarriorSetupCard(
        title: 'الفريق الأحمر',
        accent: const Color(0xFFF28C7E),
        controller: _redNameController,
        young: _redYoung,
        veteran: _redVeteran,
        character: _redCharacter,
        onCharacterChanged: (value) => setState(() => _redCharacter = value),
        onYoungChanged: (value) => setState(() {
          _redYoung = value;
          if (value) _redVeteran = false;
        }),
        onVeteranChanged: (value) => setState(() {
          _redVeteran = value;
          if (value) _redYoung = false;
        }),
      ),
      WarriorSetupCard(
        title: 'الفريق الأزرق',
        accent: const Color(0xFF8BC9F2),
        controller: _blueNameController,
        young: _blueYoung,
        veteran: _blueVeteran,
        character: _blueCharacter,
        onCharacterChanged: (value) => setState(() => _blueCharacter = value),
        onYoungChanged: (value) => setState(() {
          _blueYoung = value;
          if (value) _blueVeteran = false;
        }),
        onVeteranChanged: (value) => setState(() {
          _blueVeteran = value;
          if (value) _blueYoung = false;
        }),
      ),
      Center(
        child: FantasyButton(label: 'ابدأ', onPressed: _startTeams),
      ),
      const SizedBox(height: 28),
      ExpansionTile(
        title: const Text(
          'اللعب أونلاين',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontWeight: FontWeight.w700,
            color: gold,
            fontSize: 22,
          ),
        ),
        collapsedBackgroundColor: const Color(0xB309141C),
        backgroundColor: const Color(0xD909141C),
        iconColor: gold,
        collapsedIconColor: gold,
        childrenPadding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
        children: [
          FantasyButton(
            label: 'فتح غرفة',
            icon: Icons.add_home_outlined,
            onPressed: _openRoomCreation,
          ),
          const SizedBox(height: 16),
          FantasyButton(
            label: 'الدخول إلى غرفة',
            icon: Icons.login,
            onPressed: _openRoomEntry,
          ),
        ],
      ),
    ],
  );
}

class CreateRoomScreen extends StatelessWidget {
  const CreateRoomScreen({super.key});
  @override
  Widget build(BuildContext context) => const OnlineEntryScreen(join: false);
}

class RoomEntryScreen extends StatelessWidget {
  const RoomEntryScreen({super.key});
  @override
  Widget build(BuildContext context) => const OnlineEntryScreen(join: true);
}

class FantasyButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  const FantasyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () {
        unawaited(MenuAudio.playClick());
        onPressed();
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minWidth: 216, minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF54320F), Color(0xFF21170D)],
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFC89232), width: 2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black87,
              blurRadius: 12,
              offset: Offset(0, 7),
            ),
            BoxShadow(color: Color(0xFF5A3510), blurRadius: 0, spreadRadius: 4),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, color: gold, size: 22),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                softWrap: true,
                style: const TextStyle(
                  color: gold,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
