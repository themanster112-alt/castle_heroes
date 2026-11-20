import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'player_profile.dart';
import 'race_game.dart';

/// "رحلة الممالك": the solo journey. Five kingdoms of six stages; each stage
/// is a whole solo castle (14 questions) whose hard pieces grow with the
/// journey, and gives 1-3 stars. One star opens the next stage.
class Kingdom {
  final String name, emoji;

  /// Placeholder map colours (sky to ground) and its scattered props, until
  /// the kingdom has its own picture ([mapAsset]).
  final List<Color> colors;
  final Color accent;
  final List<String> props;
  final String? mapAsset;

  /// Where the kingdom's badge sits on the world map (fractions).
  final Offset badge;
  const Kingdom({
    required this.name,
    required this.emoji,
    required this.colors,
    required this.accent,
    required this.props,
    required this.badge,
    this.mapAsset,
  });
}

const kingdoms = [
  Kingdom(
    name: 'مملكة الرمال',
    emoji: '🏜️',
    colors: [Color(0xFFFFD98A), Color(0xFFE8A64B)],
    accent: Color(0xFFE39A2D),
    props: ['🌴', '🐪', '🌵', '🏺', '🌴', '🐫'],
    badge: Offset(.28, .91),
  ),
  Kingdom(
    name: 'مملكة الغابة',
    emoji: '🌲',
    colors: [Color(0xFFB7E59A), Color(0xFF4E9B47)],
    accent: Color(0xFF3F9A45),
    props: ['🌳', '🍄', '🌲', '🦌', '🌸', '🌳'],
    badge: Offset(.22, .66),
  ),
  Kingdom(
    name: 'مملكة الجبال',
    emoji: '⛰️',
    colors: [Color(0xFFE6F2FF), Color(0xFF8FA9C8)],
    accent: Color(0xFF5F86B8),
    props: ['🏔️', '🌲', '❄️', '⛄', '🏔️', '❄️'],
    badge: Offset(.20, .42),
  ),
  Kingdom(
    name: 'مملكة البحار',
    emoji: '🌊',
    colors: [Color(0xFF9BE7F0), Color(0xFF1C93B5)],
    accent: Color(0xFF1689A8),
    props: ['🏝️', '⛵', '🐚', '🐬', '🌴', '⚓'],
    badge: Offset(.80, .30),
  ),
  Kingdom(
    name: 'قلعة الملوك',
    emoji: '👑',
    colors: [Color(0xFFFFF1B8), Color(0xFFD9A93A)],
    accent: Color(0xFFC08A12),
    props: ['✨', '🏰', '⚜️', '✨', '🦁', '⚜️'],
    badge: Offset(.22, .15),
  ),
];

const stagesPerKingdom = 6;
const journeyStages = stagesPerKingdom * 5;

/// The six stages of a kingdom map, bottom to top (fractions).
const _stageSpots = [
  Offset(.50, .86),
  Offset(.74, .73),
  Offset(.32, .60),
  Offset(.68, .47),
  Offset(.30, .34),
  Offset(.54, .19),
];

/// Hard and medium stones per stage (the rest are easy): the first kingdom
/// meets its first hard question late, and two in its last stage.
const _hard = [
  0, 0, 0, 1, 1, 2, //
  2, 2, 3, 3, 4, 4, //
  4, 5, 5, 6, 6, 7, //
  6, 7, 7, 8, 8, 9, //
  8, 9, 9, 10, 10, 11,
];
const _medium = [
  3, 4, 4, 5, 5, 5, //
  6, 6, 6, 7, 7, 7, //
  7, 7, 7, 6, 6, 6, //
  6, 6, 6, 5, 5, 5, //
  6, 5, 5, 4, 4, 3,
];

class JourneyStage {
  /// 1 to 30.
  final int number;
  final WarriorAge age;
  const JourneyStage(this.number, this.age);

  int get kingdom => (number - 1) ~/ stagesPerKingdom;
  int get step => (number - 1) % stagesPerKingdom;

  /// The last stage of each kingdom.
  bool get guardian => step == stagesPerKingdom - 1;
  JourneyStage? get next =>
      number < journeyStages ? JourneyStage(number + 1, age) : null;

  /// Children meet fewer hard questions (their bank has fewer).
  int get hardStones {
    final hard = _hard[number - 1];
    return age == WarriorAge.child ? (hard * .6).round() : hard;
  }

  int get mediumStones => min(
    RaceMatch.stationCount - hardStones,
    _medium[number - 1] + _hard[number - 1] - hardStones,
  );
  int get easyStones => RaceMatch.stationCount - mediumStones - hardStones;

  /// Stone 1 (the castle base) first: easy, then medium, then hard (towers).
  List<int> get stoneLevels => [
    for (var i = 0; i < easyStones; i++) 1,
    for (var i = 0; i < mediumStones; i++) 2,
    for (var i = 0; i < hardStones; i++) 3,
  ];

  int get maxPoints => stoneLevels.fold(0, (sum, level) => sum + level * 10);

  /// Points for one, two and three stars.
  int get oneStar => (maxPoints * .5).round();
  int get twoStars => (maxPoints * .7).round();
  int get threeStars => (maxPoints * .9).round();

  int starsFor(int score) => score >= threeStars
      ? 3
      : score >= twoStars
      ? 2
      : score >= oneStar
      ? 1
      : 0;
}

/// Stars per stage, saved on the device for each age group.
abstract final class JourneyProgress {
  static String _key(WarriorAge age) => 'journey_stars_v1_${age.name}';

  static Future<List<int>> load(WarriorAge age) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_key(age)) ?? '[]') as List;
      return [
        for (var i = 0; i < journeyStages; i++)
          i < saved.length ? (saved[i] as int).clamp(0, 3) : 0,
      ];
    } catch (_) {
      return List.filled(journeyStages, 0);
    }
  }

  /// Keeps the best result of the stage; returns the stars it now has.
  static Future<int> record(JourneyStage stage, int stars) async {
    final all = await load(stage.age);
    all[stage.number - 1] = max(all[stage.number - 1], stars);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(stage.age), jsonEncode(all));
    } catch (_) {}
    return all[stage.number - 1];
  }

  static bool stageOpen(List<int> stars, int number) =>
      number == 1 || stars[number - 2] > 0;

  static bool kingdomOpen(List<int> stars, int kingdom) =>
      stageOpen(stars, kingdom * stagesPerKingdom + 1);

  static int kingdomStars(List<int> stars, int kingdom) => stars
      .skip(kingdom * stagesPerKingdom)
      .take(stagesPerKingdom)
      .fold(0, (a, b) => a + b);
}

Widget _starRow(int stars, {double size = 16}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < 3; i++)
      Icon(
        i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
        size: size,
        color: i < stars ? const Color(0xFFFFC928) : Colors.white70,
      ),
  ],
);

/// Opens a stage as a solo castle; true when the player chose the next stage.
Future<bool> _playStage(BuildContext context, JourneyStage stage) async {
  final profile = await ProfileStore.load();
  if (!context.mounted) return false;
  final result = await Navigator.push<String>(
    context,
    MaterialPageRoute<String>(
      builder: (_) => CastleRaceScreen(
        names: [profile.name],
        ages: [stage.age],
        characters: [profile.character],
        stage: stage,
      ),
    ),
  );
  return result == 'next';
}

/// The world map: the five kingdoms on one picture.
class JourneyScreen extends StatefulWidget {
  final WarriorAge age;
  const JourneyScreen({super.key, required this.age});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  List<int>? _stars;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final stars = await JourneyProgress.load(widget.age);
    if (mounted) setState(() => _stars = stars);
  }

  Future<void> _openKingdom(int index) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => KingdomScreen(kingdom: index, age: widget.age),
      ),
    );
    await _reload();
  }

  Future<void> _freePlay() async {
    final profile = await ProfileStore.load();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CastleRaceScreen(
          names: [profile.name],
          ages: [widget.age],
          characters: [profile.character],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stars = _stars;
    final total = stars?.fold(0, (a, b) => a + b) ?? 0;
    return Scaffold(
      backgroundColor: const Color(0xFF7EC8F2),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: const Color(0x66000000),
        foregroundColor: Colors.white,
        title: Text('رحلة الممالك • ⭐ $total/${journeyStages * 3}'),
        centerTitle: true,
        actions: [
          TextButton.icon(
            key: const ValueKey('journey-free-play'),
            onPressed: _freePlay,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.castle_outlined),
            label: const Text('لعبة حرة'),
          ),
        ],
      ),
      body: stars == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, box) {
                // The picture keeps its shape: as wide as fits, then scrolls.
                final width = min(box.maxWidth, 600.0);
                final height = width * 1672 / 941;
                return SingleChildScrollView(
                  reverse: true,
                  child: Center(
                    child: SizedBox(
                      width: width,
                      height: max(height, box.maxHeight),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              'assets/backgrounds/journey_world.jpg',
                              fit: BoxFit.cover,
                              alignment: Alignment.bottomCenter,
                            ),
                          ),
                          for (var k = 0; k < kingdoms.length; k++)
                            _badge(k, stars, width, max(height, box.maxHeight)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _badge(int k, List<int> stars, double width, double height) {
    final kingdom = kingdoms[k];
    final open = JourneyProgress.kingdomOpen(stars, k);
    const badgeWidth = 150.0;
    final left = (kingdom.badge.dx * width - badgeWidth / 2).clamp(
      6.0,
      width - badgeWidth - 6,
    );
    return Positioned(
      left: left,
      top: kingdom.badge.dy * height - 34,
      width: badgeWidth,
      child: Material(
        color: open ? const Color(0xE6142030) : const Color(0xCC3A3A3A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: open ? kingdom.accent : Colors.white38,
            width: 2,
          ),
        ),
        elevation: 6,
        child: InkWell(
          key: ValueKey('kingdom-$k'),
          borderRadius: BorderRadius.circular(16),
          onTap: open
              ? () => _openKingdom(k)
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تنفتح ${kingdom.name} بعد إنهاء ${kingdoms[k - 1].name}',
                    ),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${open ? kingdom.emoji : '🔒'} ${kingdom.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  '⭐ ${JourneyProgress.kingdomStars(stars, k)}/${stagesPerKingdom * 3}',
                  style: const TextStyle(color: raceGold, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One kingdom: six stages on a winding path.
class KingdomScreen extends StatefulWidget {
  final int kingdom;
  final WarriorAge age;

  /// Opened from the last stage of the previous kingdom: its first stage
  /// starts at once.
  final JourneyStage? startWith;
  const KingdomScreen({
    super.key,
    required this.kingdom,
    required this.age,
    this.startWith,
  });
  @override
  State<KingdomScreen> createState() => _KingdomScreenState();
}

class _KingdomScreenState extends State<KingdomScreen> {
  List<int>? _stars;

  @override
  void initState() {
    super.initState();
    _reload();
    if (widget.startWith case final stage?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(stage);
      });
    }
  }

  Future<void> _reload() async {
    final stars = await JourneyProgress.load(widget.age);
    if (mounted) setState(() => _stars = stars);
  }

  /// Shows the stage card, plays it, and goes on while the player asks for
  /// the next stage.
  Future<void> _open(JourneyStage stage) async {
    JourneyStage? current = stage;
    while (current != null) {
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => _StageIntro(stage: current!),
      );
      if (go != true || !mounted) break;
      final next = await _playStage(context, current) ? current.next : null;
      await _reload();
      if (next != null && next.kingdom != widget.kingdom && mounted) {
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => KingdomScreen(
              kingdom: next.kingdom,
              age: widget.age,
              startWith: next,
            ),
          ),
        );
        return;
      }
      current = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    final kingdom = kingdoms[widget.kingdom];
    final stars = _stars;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: const Color(0x66000000),
        foregroundColor: Colors.white,
        title: Text(
          '${kingdom.emoji} ${kingdom.name}'
          '${stars == null ? '' : ' • ⭐ ${JourneyProgress.kingdomStars(stars, widget.kingdom)}/${stagesPerKingdom * 3}'}',
        ),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, box.maxHeight);
          final spots = [
            for (final spot in _stageSpots)
              Offset(spot.dx * size.width, spot.dy * size.height),
          ];
          return Stack(
            children: [
              Positioned.fill(
                child: kingdom.mapAsset != null
                    ? Image.asset(kingdom.mapAsset!, fit: BoxFit.cover)
                    : CustomPaint(painter: _KingdomPainter(kingdom, spots)),
              ),
              if (kingdom.mapAsset == null) ..._props(kingdom, size),
              if (stars != null)
                for (var i = 0; i < stagesPerKingdom; i++)
                  _node(
                    JourneyStage(
                      widget.kingdom * stagesPerKingdom + i + 1,
                      widget.age,
                    ),
                    spots[i],
                    stars,
                    kingdom,
                  ),
            ],
          );
        },
      ),
    );
  }

  /// Scattered decorations beside the path (placeholder maps).
  List<Widget> _props(Kingdom kingdom, Size size) {
    const places = [
      Offset(.10, .80),
      Offset(.88, .88),
      Offset(.12, .48),
      Offset(.90, .58),
      Offset(.86, .30),
      Offset(.12, .20),
    ];
    return [
      for (var i = 0; i < places.length; i++)
        Positioned(
          left: places[i].dx * size.width - 24,
          top: places[i].dy * size.height - 24,
          child: Text(
            kingdom.props[i % kingdom.props.length],
            style: const TextStyle(fontSize: 42),
          ),
        ),
    ];
  }

  Widget _node(
    JourneyStage stage,
    Offset at,
    List<int> stars,
    Kingdom kingdom,
  ) {
    final open = JourneyProgress.stageOpen(stars, stage.number);
    final earned = stars[stage.number - 1];
    final current = open && earned == 0;
    final size = stage.guardian ? 70.0 : 58.0;
    return Positioned(
      left: at.dx - size / 2,
      top: at.dy - size / 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            key: ValueKey('stage-${stage.number}'),
            onTap: open
                ? () => _open(stage)
                : () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'أنهِ المرحلة السابقة بنجمة واحدة على الأقل',
                      ),
                    ),
                  ),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: open ? const Color(0xFFFFF6DE) : const Color(0xFFBDBDBD),
                border: Border.all(
                  color: current
                      ? const Color(0xFFFFC928)
                      : open
                      ? kingdom.accent
                      : Colors.white70,
                  width: current ? 5 : 4,
                ),
                boxShadow: [
                  const BoxShadow(color: Colors.black38, blurRadius: 8),
                  if (current)
                    const BoxShadow(color: Color(0xAAFFC928), blurRadius: 22),
                ],
              ),
              alignment: Alignment.center,
              child: open
                  ? Text(
                      stage.guardian ? '👑' : '${stage.number}',
                      style: TextStyle(
                        fontSize: stage.guardian ? 30 : 22,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF4A2A08),
                      ),
                    )
                  : const Icon(Icons.lock, color: Colors.white),
            ),
          ),
          if (earned > 0) _starRow(earned),
        ],
      ),
    );
  }
}

/// Placeholder kingdom map: sky-to-ground colours and a stone path joining
/// the six stages.
class _KingdomPainter extends CustomPainter {
  final Kingdom kingdom;
  final List<Offset> spots;
  _KingdomPainter(this.kingdom, this.spots);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: kingdom.colors,
        ).createShader(Offset.zero & size),
    );
    final path = Path()..moveTo(size.width * .5, size.height);
    var from = Offset(size.width * .5, size.height);
    for (final to in spots) {
      final mid = (from.dy + to.dy) / 2;
      path.cubicTo(from.dx, mid, to.dx, mid, to.dx, to.dy);
      from = to;
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 46
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x55000000),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 38
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE9D3A4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0x55A27A3A),
    );
  }

  @override
  bool shouldRepaint(_KingdomPainter old) =>
      old.kingdom != kingdom || old.spots != spots;
}

/// What a stage holds, before it starts.
class _StageIntro extends StatelessWidget {
  final JourneyStage stage;
  const _StageIntro({required this.stage});

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('stage-intro'),
    title: Text(
      stage.guardian
          ? '👑 مرحلة الحارس • ${kingdoms[stage.kingdom].name}'
          : 'المرحلة ${stage.number}',
      textAlign: TextAlign.center,
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('14 سؤالًا على قلعة كاملة'),
        const SizedBox(height: 8),
        Text(
          '🟢 ${stage.easyStones} سهل • 🟡 ${stage.mediumStones} متوسط • 🔴 ${stage.hardStones} صعب',
        ),
        const SizedBox(height: 12),
        Text('⭐ ${stage.oneStar} نقطة لتنجح وتفتح المرحلة التالية'),
        Text('⭐⭐ ${stage.twoStars} نقطة'),
        Text('⭐⭐⭐ ${stage.threeStars} نقطة'),
      ],
    ),
    actionsAlignment: MainAxisAlignment.center,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('رجوع'),
      ),
      FilledButton(
        key: const ValueKey('stage-start'),
        onPressed: () => Navigator.pop(context, true),
        style: FilledButton.styleFrom(
          backgroundColor: raceGold,
          foregroundColor: const Color(0xFF21170D),
        ),
        child: const Text('ابدأ المرحلة', style: TextStyle(fontSize: 18)),
      ),
    ],
  );
}

/// Under the victory report of a stage: the stars and where to go next.
class StageResult extends StatelessWidget {
  final JourneyStage stage;
  final int score;
  final VoidCallback onNext, onMap;
  const StageResult({
    super.key,
    required this.stage,
    required this.score,
    required this.onNext,
    required this.onMap,
  });

  @override
  Widget build(BuildContext context) {
    final stars = stage.starsFor(score);
    final next = stage.next;
    return Container(
      key: const ValueKey('stage-result'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xE610192E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: raceGold, width: 2),
      ),
      child: Column(
        children: [
          Text(
            stage.guardian
                ? 'مرحلة الحارس • ${kingdoms[stage.kingdom].name}'
                : 'المرحلة ${stage.number}',
            style: const TextStyle(color: raceGold, fontSize: 18),
          ),
          _starRow(stars, size: 40),
          Text(
            stars == 0
                ? 'تحتاج ${stage.oneStar} نقطة للنجمة الأولى. حاول مجددًا!'
                : stars < 3
                ? 'للنجمة التالية: ${stars == 1 ? stage.twoStars : stage.threeStars} نقطة'
                : 'ثلاث نجوم! أداء أبطال 🏆',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (stars > 0 && next != null)
                FilledButton.icon(
                  key: const ValueKey('stage-next'),
                  onPressed: onNext,
                  style: FilledButton.styleFrom(
                    backgroundColor: raceGold,
                    foregroundColor: const Color(0xFF21170D),
                  ),
                  icon: const Icon(Icons.arrow_back),
                  label: Text(
                    next.kingdom != stage.kingdom
                        ? 'إلى ${kingdoms[next.kingdom].name}'
                        : 'المرحلة التالية',
                  ),
                ),
              OutlinedButton.icon(
                key: const ValueKey('stage-map'),
                onPressed: onMap,
                icon: const Icon(Icons.map_outlined),
                label: const Text('الخريطة'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
