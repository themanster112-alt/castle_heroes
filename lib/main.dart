import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ads.dart';
import 'app_update.dart';
import 'race_game.dart';
import 'menu_audio.dart';
import 'player_setup.dart';
import 'castle_character.dart';
import 'daily_challenge.dart';
import 'journey.dart';
import 'online_screen.dart';
import 'game_information.dart';
import 'account.dart';
import 'online_service.dart';
import 'player_profile.dart';
import 'profile_screen.dart';
import 'intro_motion.dart';
import 'reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MenuAudio.initialize();
  await GameAudio.initialize();
  Account.startSync();
  unawaited(GameAds.start());
  unawaited(GameAudio.music('menu'));
  runApp(CastleHeroesApp(motion: await IntroMotion.dueToday()));
}

const gold = Color(0xFFE9BD66);
const navy = Color(0xFF10192E);

class CastleHeroesApp extends StatelessWidget {
  /// Opens with the short motion (first launch of the day).
  final bool motion;
  const CastleHeroesApp({super.key, this.motion = false});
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
      // Screens come in with a soft fade and rise.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
    ),
    builder: (_, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: motion ? const IntroMotion(next: IntroScreen()) : const IntroScreen(),
  );
}

class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});
  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  bool _busy = false;

  /// A Google player who comes back (or just signed in): "أهلًا …" on this
  /// page, then "متابعة" takes them in.
  String? _welcome;

  /// A slow push-in on the castle, once (it ends, so the device rests).
  late final AnimationController _camera = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void initState() {
    super.initState();
    _camera.forward();
    Account.returningName().then((name) {
      if (name != null && mounted && _welcome == null) _greet(name);
    });
  }

  void _greet(String name) => setState(() => _welcome = name);

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _enter() => Navigator.pushReplacement(
    context,
    MaterialPageRoute<void>(builder: (_) => const ModeSelectionScreen()),
  );

  Future<void> _google() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final name = await Account.signInWithGoogle();
      if (!mounted) return;
      _greet(name);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 12),
            content: Text(Account.error(error)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Fades and slides in after [delay] milliseconds.
  Widget _appear(int delay, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 900 + delay),
      curve: Interval(delay / (900 + delay), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 30 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    return ExitGuard(
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0A),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // One picture across the whole screen (no seams), slowly closing in.
            AnimatedBuilder(
              animation: _camera,
              builder: (context, child) => Transform.scale(
                scale: calm
                    ? 1.0
                    : 1 + .08 * Curves.easeInOut.transform(_camera.value),
                alignment: const Alignment(0, .1),
                child: child,
              ),
              child: Image.asset(
                'assets/backgrounds/intro.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -.1),
                semanticLabel: 'أبطال القلعة',
              ),
            ),
            // Darker towards the buttons so they read clearly.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .55, 1],
                  colors: [
                    Color(0x33000000),
                    Color(0x00000000),
                    Color(0xE6000000),
                  ],
                ),
              ),
            ),
            // The two heroes stay where the opening motion left them.
            const IntroHeroes(),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                child: _welcome != null
                    ? Column(
                        key: const ValueKey('intro-welcome'),
                        children: [
                          const Spacer(),
                          _appear(
                            0,
                            Text(
                              _welcome!.isEmpty
                                  ? 'أهلًا بعودتك! 👋'
                                  : 'أهلًا $_welcome! 👋',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: raceGold,
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                shadows: [
                                  Shadow(color: Colors.black, blurRadius: 10),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          _appear(
                            300,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: FantasyButton(
                                key: const ValueKey('intro-continue'),
                                label: 'متابعة',
                                icon: Icons.play_arrow_rounded,
                                onPressed: _enter,
                              ),
                            ),
                          ),
                          const SizedBox(height: 40),
                        ],
                      )
                    : Column(
                        children: [
                          const Spacer(),
                          _appear(
                            300,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: FantasyButton(
                                key: const ValueKey('intro-guest'),
                                label: 'ادخل كضيف',
                                icon: Icons.play_arrow_rounded,
                                onPressed: _enter,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _appear(
                            600,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 340),
                              child: _busy
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : OutlinedButton.icon(
                                      key: const ValueKey('intro-google'),
                                      onPressed: _google,
                                      // Solid, so it reads over the picture.
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFF21170D,
                                        ),
                                        backgroundColor: const Color(
                                          0xFFFFF6DE,
                                        ),
                                        side: const BorderSide(
                                          color: gold,
                                          width: 2,
                                        ),
                                        minimumSize: const Size.fromHeight(52),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.account_circle_outlined,
                                      ),
                                      label: const Text(
                                        'الدخول بحساب Google',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _appear(
                            900,
                            const Text(
                              'سجّل دخولك لتحفظ أوسمتك على كل أجهزتك',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(blurRadius: 6),
                                  Shadow(blurRadius: 2),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ModeSelectionScreen extends StatefulWidget {
  const ModeSelectionScreen({super.key});
  @override
  State<ModeSelectionScreen> createState() => _ModeSelectionScreenState();
}

class _ModeSelectionScreenState extends State<ModeSelectionScreen> {
  int _unseen = 0;

  @override
  void initState() {
    super.initState();
    ProfileStore.unseenChanged.addListener(_loadUnseen);
    _loadUnseen();
    // The player's age sets how many ads (online games keep it).
    ProfileStore.load().then(
      (profile) => GameAds.children = profile.age == WarriorAge.child,
    );
    // Today's visit counts toward the visit badges.
    ProfileStore.recordOpen().then((awards) async {
      if (mounted) await showBadgeAwards(context, awards);
      // After the badges, so the permission question comes second.
      await Reminders.visit();
      // Then a newer version on Google Play, if there is one.
      if (mounted) await AppUpdate.check(context);
    });
  }

  Future<void> _loadUnseen() async {
    final count = await ProfileStore.unseenBadges();
    if (mounted) setState(() => _unseen = count);
    await _loadDaily();
  }

  /// The streak and whether today's challenge waits.
  int _streak = 0;
  bool _dailyWaiting = true;

  Future<void> _loadDaily() async {
    final age = (await ProfileStore.load()).age ?? WarriorAge.child;
    final streak = await dailyStreak(age);
    final waiting = await dailyWaiting(age);
    if (mounted) {
      setState(() {
        _streak = streak;
        _dailyWaiting = waiting;
      });
    }
  }

  Future<void> _openDaily() async {
    final profile = await ProfileStore.load();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => profile.isSet && profile.age != null
            ? DailyChallengeScreen(age: profile.age!)
            : const WarriorSetupScreen(),
      ),
    );
    await _loadDaily();
  }

  @override
  void dispose() {
    ProfileStore.unseenChanged.removeListener(_loadUnseen);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExitGuard(
    child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // One picture across the whole screen (no second, darker copy
          // showing above and below it).
          Positioned.fill(
            child: Image.asset(
              'assets/backgrounds/home_heroes.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(0, .2),
              excludeFromSemantics: true,
            ),
          ),
          // Darker at the foot so the buttons stand out from the road.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .55, 1],
                colors: [
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xB3000000),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 28,
                ),
                child: Column(
                  children: [
                    // The title in the sky above the castle.
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'اختر طريقة اللعب',
                        key: ValueKey('home-title'),
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 46,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFFE7A0),
                          shadows: [
                            Shadow(
                              color: Color(0xFF5A3510),
                              offset: Offset(0, 3),
                              blurRadius: 2,
                            ),
                            Shadow(color: Colors.black54, blurRadius: 14),
                          ],
                        ),
                      ),
                    ),
                    // The daily challenge under the title, half the screen
                    // wide, above the heroes' faces.
                    const SizedBox(height: 10),
                    SizedBox(
                      width: min(constraints.maxWidth * .5, 260),
                      child: Badge(
                        isLabelVisible: _dailyWaiting,
                        smallSize: 14,
                        backgroundColor: const Color(0xFFE53935),
                        offset: const Offset(-2, -2),
                        child: _DailyBanner(
                          streak: _streak,
                          onPressed: _openDaily,
                        ),
                      ),
                    ),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: FantasyButton(
                        label: 'لعب فردي',
                        icon: Icons.person,
                        // The journey; the first time asks the name and age.
                        onPressed: () async {
                          final profile = await ProfileStore.load();
                          if (!context.mounted) return;
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  profile.isSet && profile.age != null
                                  ? JourneyScreen(age: profile.age!)
                                  : const WarriorSetupScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: FantasyButton(
                        label: 'لعب جماعي',
                        icon: Icons.groups,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const TeamSetupScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Badge(
                        key: const ValueKey('unseen-badges'),
                        isLabelVisible: _unseen > 0,
                        label: Text('$_unseen'),
                        largeSize: 24,
                        textStyle: const TextStyle(fontSize: 15),
                        offset: const Offset(-6, -4),
                        child: FantasyButton(
                          label: _unseen > 0
                              ? 'ملفي الشخصي • جديد!'
                              : 'ملفي الشخصي',
                          icon: Icons.military_tech,
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const ProfileScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        MusicToggleButton(),
                        SoundToggleButton(),
                        ReminderToggleButton(),
                        AboutGameButton(),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The daily challenge on the home screen: a small gold-rimmed wooden sign
/// in the dress of the other buttons.
class _DailyBanner extends StatelessWidget {
  final int streak;
  final VoidCallback onPressed;
  const _DailyBanner({required this.streak, required this.onPressed});

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      key: const ValueKey('home-daily'),
      borderRadius: BorderRadius.circular(22),
      onTap: () {
        unawaited(MenuAudio.playClick());
        onPressed();
      },
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF54320F), Color(0xFF21170D)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFFC928), width: 2),
          boxShadow: const [
            BoxShadow(color: Color(0x99FFC928), blurRadius: 10),
            BoxShadow(
              color: Colors.black54,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('⚡', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 6),
              const Text(
                'تحدّي اليوم',
                style: TextStyle(
                  color: gold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (streak > 0) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x55000000),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '🔥 $streak',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
    final age = _youngWarrior ? WarriorAge.child : WarriorAge.adult;
    ProfileStore.adopt(name, age, _character).then((_) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => JourneyScreen(age: age)),
      );
    });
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

enum ChallengeMode { local, online }

class TeamSetupScreen extends StatefulWidget {
  /// Tests open a section directly; players choose it first.
  final ChallengeMode? initialMode;
  const TeamSetupScreen({super.key, this.initialMode});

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
  CastleCharacter _blueCharacter = CastleCharacter.guardianGirl;
  late ChallengeMode? _mode = widget.initialMode;
  PlayerProfile? _profile;

  /// 0 = red, 1 = blue: the side using the saved profile (gets the badges).
  int? _ownerLane;

  /// The team whose details are open (0 = red, 1 = blue); the other is a bar.
  int _openTeam = 0;
  Stream<List<PublicRoom>>? _lobby;

  @override
  void initState() {
    super.initState();
    ProfileStore.load().then((profile) {
      if (mounted) setState(() => _profile = profile);
    });
    if (_mode == ChallengeMode.online) _openLobby();
  }

  @override
  void dispose() {
    _redNameController.dispose();
    _blueNameController.dispose();
    super.dispose();
  }

  void _openLobby() {
    if (_lobby != null || !OnlineEntryScreen.loadLobby) return;
    OnlineService.connect().then((service) {
      if (mounted) setState(() => _lobby = service.publicRooms());
    }, onError: (Object _) {});
  }

  void _useSaved(int lane, bool use) {
    final profile = _profile;
    if (profile == null || !profile.isSet) return;
    setState(() {
      if (!use) {
        if (_ownerLane == lane) _ownerLane = null;
        return;
      }
      _ownerLane = lane;
      final young = profile.age == WarriorAge.child;
      final veteran = profile.age == WarriorAge.adult;
      if (lane == 0) {
        _redNameController.text = profile.name;
        _redYoung = young;
        _redVeteran = veteran;
        _redCharacter = profile.character;
      } else {
        _blueNameController.text = profile.name;
        _blueYoung = young;
        _blueVeteran = veteran;
        _blueCharacter = profile.character;
      }
    });
  }

  void _startTeams() {
    if (_redNameController.text.trim().isEmpty ||
        _blueNameController.text.trim().isEmpty ||
        (!_redYoung && !_redVeteran) ||
        (!_blueYoung && !_blueVeteran)) {
      // Open the team that still needs a name or an age.
      final redReady =
          _redNameController.text.trim().isNotEmpty &&
          (_redYoung || _redVeteran);
      setState(() => _openTeam = redReady ? 1 : 0);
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
        // Lane 0 is the blue (left) half of the castle, lane 1 the red one.
        builder: (_) => CastleRaceScreen(
          names: [
            _blueNameController.text.trim(),
            _redNameController.text.trim(),
          ],
          ages: [
            _blueYoung ? WarriorAge.child : WarriorAge.adult,
            _redYoung ? WarriorAge.child : WarriorAge.adult,
          ],
          characters: [_blueCharacter, _redCharacter],
          ownerLane: _ownerLane == null ? null : 1 - _ownerLane!,
        ),
      ),
    );
  }

  void _openOnline({required bool join, String? code}) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OnlineEntryScreen(join: join, initialCode: code),
      ),
    );
  }

  Widget _savedNameBox(int lane) {
    final profile = _profile;
    if (profile == null || !profile.isSet) return const SizedBox.shrink();
    return CheckboxListTile(
      key: ValueKey('use-saved-${lane == 0 ? 'red' : 'blue'}'),
      value: _ownerLane == lane,
      onChanged: (value) => _useSaved(lane, value ?? false),
      title: Text('استخدم اسمي المحفوظ (${profile.name})'),
      subtitle: const Text('الأوسمة تُحسب لهذا الفريق'),
      controlAffinity: ListTileControlAffinity.leading,
      tileColor: const Color(0xB309141C),
    );
  }

  /// A closed team: one line with its colour and name; tap to open it.
  Widget _teamBar(int lane) {
    final red = lane == 0;
    final accent = red ? const Color(0xFFF28C7E) : const Color(0xFF8BC9F2);
    final name = (red ? _redNameController : _blueNameController).text.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: const Color(0xD909141C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: accent, width: 2),
        ),
        child: ListTile(
          key: ValueKey('team-bar-${red ? 'red' : 'blue'}'),
          onTap: () => setState(() => _openTeam = lane),
          leading: Icon(Icons.shield, color: accent),
          title: Text(
            red ? 'الفريق الأحمر' : 'الفريق الأزرق',
            style: TextStyle(color: accent, fontWeight: FontWeight.bold),
          ),
          subtitle: Text(name.isEmpty ? 'اضغط لإدخال البيانات' : name),
          trailing: Icon(Icons.expand_more, color: accent),
        ),
      ),
    );
  }

  Widget _modeButton(
    ChallengeMode mode,
    String label,
    String subtitle,
    IconData icon,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Center(
      child: Opacity(
        opacity: _mode == null || _mode == mode ? 1 : .6,
        child: FantasyButton(
          label: label,
          subtitle: subtitle,
          icon: icon,
          trailing: _mode == mode ? Icons.expand_less : Icons.expand_more,
          onPressed: () {
            setState(() => _mode = _mode == mode ? null : mode);
            if (mode == ChallengeMode.online) _openLobby();
          },
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PlayerSetupBackdrop(
    children: [
      _modeButton(
        ChallengeMode.local,
        'لعب محلي',
        '(على نفس الموبايل)',
        Icons.people,
      ),
      _modeButton(
        ChallengeMode.online,
        'لعب أونلاين',
        'العب مع صديق',
        Icons.public,
      ),
      const SizedBox(height: 8),
      if (_mode == ChallengeMode.local) ...[
        if (_openTeam != 0)
          _teamBar(0)
        else ...[
          _savedNameBox(0),
          WarriorSetupCard(
            title: 'الفريق الأحمر',
            accent: const Color(0xFFF28C7E),
            controller: _redNameController,
            young: _redYoung,
            veteran: _redVeteran,
            // The saved player's character comes from "ملفي الشخصي".
            character: _ownerLane == 0 ? null : _redCharacter,
            onCharacterChanged: (value) =>
                setState(() => _redCharacter = value),
            onYoungChanged: (value) => setState(() {
              _redYoung = value;
              if (value) _redVeteran = false;
            }),
            onVeteranChanged: (value) => setState(() {
              _redVeteran = value;
              if (value) _redYoung = false;
            }),
          ),
        ],
        if (_openTeam != 1)
          _teamBar(1)
        else ...[
          _savedNameBox(1),
          WarriorSetupCard(
            title: 'الفريق الأزرق',
            accent: const Color(0xFF8BC9F2),
            controller: _blueNameController,
            young: _blueYoung,
            veteran: _blueVeteran,
            character: _ownerLane == 1 ? null : _blueCharacter,
            onCharacterChanged: (value) =>
                setState(() => _blueCharacter = value),
            onYoungChanged: (value) => setState(() {
              _blueYoung = value;
              if (value) _blueVeteran = false;
            }),
            onVeteranChanged: (value) => setState(() {
              _blueVeteran = value;
              if (value) _blueYoung = false;
            }),
          ),
        ],
        const SizedBox(height: 8),
        Center(
          child: FantasyButton(label: 'ابدأ', onPressed: _startTeams),
        ),
      ],
      if (_mode == ChallengeMode.online) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xD909141C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: gold),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الغرف العامة المفتوحة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, color: gold),
              ),
              PublicRoomList(
                lobby: _lobby,
                enabled: true,
                onJoin: (code) => _openOnline(join: true, code: code),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FantasyButton(
            label: 'فتح غرفة',
            icon: Icons.add_home_outlined,
            onPressed: () => _openOnline(join: false),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FantasyButton(
            label: 'الانضمام بكود',
            icon: Icons.login,
            onPressed: () => _openOnline(join: true),
          ),
        ),
      ],
    ],
  );
}

/// How to play, privacy and image credits, grouped off the home screen.
class AboutGameButton extends StatelessWidget {
  const AboutGameButton({super.key});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.info_outline),
    label: const Text('حول اللعبة'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حول اللعبة'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GameInformationButton(),
            GameInformationButton(privacy: true),
            ImageCreditsButton(),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    ),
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

  /// A smaller line under the label, e.g. "(على نفس الموبايل)".
  final String? subtitle;

  /// An arrow at the end showing the button opens a list.
  final IconData? trailing;

  const FantasyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.subtitle,
    this.trailing,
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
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
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              Icon(trailing, color: gold, size: 28),
            ],
          ],
        ),
      ),
    ),
  );
}

/// On the first screen of the app, the back gesture asks before leaving.
class ExitGuard extends StatelessWidget {
  final Widget child;
  const ExitGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('هل ترغب بالخروج من اللعبة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لا، أكمل اللعب'),
            ),
            TextButton(
              key: const ValueKey('exit-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('نعم، خروج'),
            ),
          ],
        ),
      );
      if (leave == true) await SystemNavigator.pop();
    },
    child: child,
  );
}
