import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ads.dart';
import 'daily_challenge.dart';
import 'first_minute.dart';
import 'share_challenge.dart';
import 'telemetry.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'player_profile.dart';
import 'profile_screen.dart' show celebrateNewTitle, showBadgeAwards;
import 'race_game.dart';

/// "رحلة الممالك": an endless solo journey. Each kingdom is a long road of
/// sections of seven stages (21 stages in the first kingdom, 28 in each
/// next one); the seven games take turns along it, a
/// wall closes every section, and the last stage is the question castle.
enum StageKind {
  memory(
    '🃏',
    'ذاكرة الحارس',
    'احفظ أماكن الكروت قبل أن تنقلب، ثم طابق كل زوجين.',
  ),
  trueFalse(
    '⚡',
    'صح ولا خطأ',
    'سؤال وجواب مقترح: صح أم خطأ؟ أجب عنها كلها قبل أن ينتهي الوقت.',
  ),

  /// A blurred picture that clears; each hint costs a star.
  eagleEye(
    '🔍',
    'الصورة الغامضة',
    'صور مموّهة: اعرفها من ثلاثة خيارات. كل تلميحين ينقصان نجمة.',
  ),
  ordering(
    '⏳',
    'ترتيب الأحداث',
    'ثلاث مجموعات من أربع بطاقات: اسحبها لترتيبها.',
  ),
  message(
    '📜',
    'رسالة الملك',
    'اسحب على الحروف لتكوّن الكلمات المخفية. كل تلميح ينقص نجمة.',
  ),
  spy(
    '🕵️',
    'الجاسوس',
    'أربعة حرّاس، واحد منهم جاسوس كلمته لا تنتمي إلى كلماتهم. اكشفه!',
  ),
  vault(
    '🔐',
    'قفل الخزنة',
    'جواب السؤال رقم هو رمز الخزنة. الخزنة تقول لك: أكبر أم أصغر.',
  ),

  /// From the second kingdom: the plural built from scattered letters.
  plurals(
    '🧱',
    'جمع وتصغير',
    'تظهر كلمة. ركّب جمع ثلاث كلمات ثم تصغير ثلاث كلمات من الحروف المبعثرة، وانتبه للحروف الزائدة.',
  ),

  /// From the third kingdom: two words, are they opposites? Fast.
  antonyms(
    '🏁',
    'سباق الأضداد',
    'كلمتان تظهران معًا: هل هما ضدّان؟ أجب بسرعة قبل أن ينتهي الوقت.',
  ),

  /// A picture hints at five words hidden in a grid of letters.
  words(
    '🔤',
    'تركيب الكلمات',
    'صورة توحي بخمس كلمات: ابحث عنها في جدول الحروف واسحب إصبعك عليها بخط مستقيم.',
  ),

  /// Pull every arrow off the board without bumping into another one.
  arrows(
    '🏹',
    'سحب الأسهم',
    'اسحب كل سهم خارج اللوح في اتجاه رأسه، بدون أن يصطدم بسهم آخر في طريقه.',
  ),

  /// Pour coloured layers between tubes until each tube holds one colour.
  /// Takes the mystery picture's place in every other section.
  colorSort(
    '🧪',
    'فرز الألوان',
    'اسكب الألوان من أنبوب إلى آخر حتى يصير كل أنبوب بلون واحد.',
  ),

  /// The other face of the guard's memory (every other section): a few
  /// cards are shown in a row, then the player puts them back in order.
  memoryOrder(
    '🃏',
    'ذاكرة الترتيب',
    'تظهر بضعة كروت بترتيب معيّن ثم تختفي. أعد ترتيبها كما ظهرت من بين كروت الطاولة.',
  ),

  /// Takes the true or false's place in every other section: press the
  /// tiles that add up to the target.
  sumTarget(
    '🎯',
    'جمع الهدف',
    'رقم هدف وبلاطات عليها أرقام: اضغط البلاطات التي مجموعها يساوي الهدف.',
  ),
  castle('🏰', 'قلعة الأسئلة', 'قلعة كاملة من 14 سؤالًا على باب القلعة.');

  const StageKind(this.emoji, this.title, this.description);
  final String emoji, title, description;

  /// The sound when the player enters the stage (its own for each game; the
  /// castle keeps the old one).
  String get entrySound => switch (this) {
    memory || memoryOrder => 'enter_memory',
    trueFalse || sumTarget => 'enter_true_false',
    eagleEye => 'enter_mystery',
    ordering => 'enter_ordering',
    spy => 'enter_spy',
    message => 'enter_message',
    vault => 'enter_vault',
    plurals => 'enter_plurals',
    antonyms => 'enter_antonyms',
    arrows => 'enter_arrows',
    words => 'enter_words',
    colorSort => 'enter_mystery',
    castle => 'stage_start',
  };

  /// The painted room of the game (shown on its stage card too).
  String get picture =>
      'assets/backgrounds/${switch (this) {
        memory || memoryOrder => 'stage_memory',
        trueFalse || sumTarget => 'stage_true_false',
        eagleEye => 'stage_mystery',
        ordering => 'stage_ordering',
        message => 'stage_message',
        spy => 'stage_spy',
        vault => 'stage_vault',
        plurals => 'stage_plural',
        antonyms => 'stage_antonyms',
        arrows => 'stage_arrows',
        words => 'stage_words',
        colorSort => 'stage_mystery',
        castle => 'castle_blue',
      }}.jpg';
}

/// Stages in a section; a wall (or the castle gate) asks for stars from it.
const sectionLength = 7;

/// The games of a section, in order. The last one changes along the journey
/// (see [slotGame]).
const _sectionGames = [
  StageKind.memory,
  StageKind.trueFalse,
  StageKind.words,
  StageKind.arrows,
  StageKind.eagleEye,
  StageKind.message,
  StageKind.vault,
];

/// The old order of a section: the daily challenge still numbers its stages
/// by it (the number only sets how hard the game is).
const _dailyOrder = [
  StageKind.memory,
  StageKind.trueFalse,
  StageKind.eagleEye,
  StageKind.ordering,
  StageKind.spy,
  StageKind.message,
  StageKind.vault,
];

/// The last game of each section (owner's plan of 2026-12-03): each kingdom
/// brings a new one - the true or false in the first, then the plurals and
/// diminutives, the antonyms and the vault - and from the fifth kingdom they
/// take turns (the true or false stays out).
///
/// Children never get the plurals and diminutives (owner's choice of
/// 2026-12-17): their second kingdom brings the antonyms, the third the vault,
/// then the antonyms and the vault take turns - and the true or false is not
/// repeated in a section.
///
/// Owner's plan of 2026-12-20: the words and the arrows games take the places
/// of the mystery picture and the ordering (the mystery picture moves to the
/// spy's place); the ordering and the spy join the turns of the last game:
/// children take antonyms, vault, ordering, spy; grown-ups plurals, antonyms,
/// vault, ordering, spy.
StageKind slotGame(int number, [WarriorAge age = WarriorAge.adult]) {
  final kingdom = kingdomOf(number);
  if (kingdom == 0) return StageKind.trueFalse;
  if (age == WarriorAge.child) {
    return const [
      StageKind.antonyms,
      StageKind.vault,
      StageKind.ordering,
      StageKind.spy,
    ][(kingdom - 1) % 4];
  }
  return const [
    StageKind.plurals,
    StageKind.antonyms,
    StageKind.vault,
    StageKind.ordering,
    StageKind.spy,
  ][(kingdom - 1) % 5];
}

/// Sections in each kingdom (0 = the first): 3, then 4 (owner's choice:
/// many kingdoms, the last title near stage 300).
int sectionsIn(int kingdom) => kingdom == 0 ? 3 : 4;

/// The first stage of [kingdom].
int kingdomStart(int kingdom) {
  var number = 1;
  for (var k = 0; k < kingdom; k++) {
    number += sectionsIn(k) * sectionLength;
  }
  return number;
}

/// The kingdom (0 = the first) of stage [number].
int kingdomOf(int number) {
  var kingdom = 0;
  while (kingdomStart(kingdom + 1) <= number) {
    kingdom++;
  }
  return kingdom;
}

/// The stages of a kingdom's last section on the castle picture (fractions
/// of it), bottom to top; the seventh is at the castle gate.
const _castleSpots = [
  Offset(.438, .912),
  Offset(.582, .772),
  Offset(.430, .644),
  Offset(.543, .509),
  Offset(.366, .402),
  Offset(.588, .294),
  Offset(.501, .192),
];
const _mapAspect = 1051 / 1496;

/// The stages of a section on a road piece (fractions of the 1024 x 1536
/// picture), bottom to top; the wall drawn at its top closes the next one.
const _roadSpots = [
  Offset(.327, .814),
  Offset(.700, .721),
  Offset(.322, .581),
  Offset(.681, .488),
  Offset(.320, .398),
  Offset(.667, .322),
  Offset(.333, .223),
];
const _roadAspect = 1024 / 1536;

/// Hard and medium stones of the question castle in each cycle (the rest
/// are easy): the first castle has two hard questions, then more.
const _castleHard = [2, 4, 7, 9, 11];
const _castleMedium = [5, 7, 6, 5, 3];

class JourneyStage {
  /// 1, 2, 3, ... without end.
  final int number;
  final WarriorAge age;

  /// Set for the daily challenge: the same content for everyone that day,
  /// and its stars go to the daily record instead of the map.
  final int? seed;

  /// The daily challenge names its game; stages follow the journey.
  final StageKind? forcedKind;
  const JourneyStage(this.number, this.age, {this.seed, this.forcedKind});

  bool get daily => seed != null;

  /// The dice of the stage: fixed by the day for the daily challenge.
  Random get random => seed == null ? Random() : Random(seed);

  /// A stage of [kind] at [level] of hardness (the daily challenge); the
  /// castle comes from the second kingdom.
  factory JourneyStage.sample(
    StageKind kind,
    int level,
    WarriorAge age, {
    int? seed,
  }) => JourneyStage(
    kind == StageKind.castle
        ? kingdomStart(2) - 1
        : 7 * level * sectionLength +
              max<int>(0, _dailyOrder.indexOf(kind)) +
              1,
    age,
    seed: seed,
    forcedKind: kind,
  );

  /// The section along the whole journey (0 = the first), and the place in
  /// it: each game comes once a section.
  int get section => (number - 1) ~/ sectionLength;
  int get position => (number - 1) % sectionLength;
  int get kingdom => kingdomOf(number);
  bool get isCastle => JourneyProgress.isCastle(number);

  /// How hard the games are: one step every seven sections (49 stages), so
  /// the hardest questions come from stage 99 (owner's choice); the counts
  /// (cards, pictures, questions) keep growing after it.
  int get cycle => section ~/ 7;

  /// Test builds only (--dart-define=TRY_ARROWS=true): the first stage of
  /// the journey is the arrows game, so it can be tried without playing on.
  static const _tryArrows = bool.fromEnvironment('TRY_ARROWS');
  static const _tryWords = bool.fromEnvironment('TRY_WORDS');

  StageKind get kind =>
      forcedKind ??
      (_tryArrows && number == 1
          ? StageKind.arrows
          : _tryWords && number == 1
          ? StageKind.words
          : isCastle
          ? StageKind.castle
          : position == sectionLength - 1
          ? slotGame(number, age)
          // The mystery picture and the colour sort take the same place in
          // turns, one section each; so do the two memory games.
          : position == 4 && section.isOdd
          ? StageKind.colorSort
          : position == 0 && section.isOdd
          ? StageKind.memoryOrder
          : position == 1 && section.isOdd
          ? StageKind.sumTarget
          : _sectionGames[position]);
  JourneyStage get next => JourneyStage(number + 1, age);

  /// Later cycles stay at the hardest row.
  int get _row => min(kingdom, _castleHard.length - 1);

  /// Children meet fewer hard questions (their bank has fewer).
  int get hardStones {
    final hard = _castleHard[_row];
    return age == WarriorAge.child ? (hard * .6).round() : hard;
  }

  int get mediumStones => min(
    RaceMatch.stationCount - hardStones,
    _castleMedium[_row] + _castleHard[_row] - hardStones,
  );
  int get easyStones => RaceMatch.stationCount - mediumStones - hardStones;

  /// Stone 1 (the castle base) first: easy, then medium, then hard (towers).
  List<int> get stoneLevels => [
    for (var i = 0; i < easyStones; i++) 1,
    for (var i = 0; i < mediumStones; i++) 2,
    for (var i = 0; i < hardStones; i++) 3,
  ];

  int get maxPoints => stoneLevels.fold(0, (sum, level) => sum + level * 10);

  /// Question castle: points for one, two and three stars.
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
  static String _key(WarriorAge age) => 'journey_stars_v2_${age.name}';

  /// Called after any journey, daily or helper star is saved (the Google
  /// account keeps a copy).
  static void Function()? onSaved;

  /// Everything the journey keeps for [age]: stage stars, daily stars and
  /// spent helper stars.
  static Future<Map<String, dynamic>> snapshot(WarriorAge age) async => {
    'j': await load(age),
    'd': {
      for (final e in (await DailyChallenge.load(age)).entries)
        '${e.key}': e.value,
    },
    'h': {for (final e in (await helpers(age)).entries) '${e.key}': e.value},
  };

  /// Adds a copy from another device: each stage, day and gate keeps the
  /// larger value. True when this device changed.
  static Future<bool> merge(WarriorAge age, Map<String, dynamic> other) async {
    var changed = false;
    final stars = await load(age);
    final theirs = [
      for (final s in other['j'] as List? ?? const []) (s as int).clamp(0, 3),
    ];
    for (var i = 0; i < theirs.length; i++) {
      if (i >= stars.length) stars.add(0);
      if (theirs[i] > stars[i]) {
        stars[i] = theirs[i];
        changed = true;
      }
    }
    Map<int, int> bigger(Map<int, int> mine, Object? cloud, int top) {
      for (final e in (cloud as Map? ?? const {}).entries) {
        final key = int.tryParse('${e.key}');
        final value = (e.value as int).clamp(0, top);
        if (key != null && value > (mine[key] ?? -1)) {
          mine[key] = value;
          changed = true;
        }
      }
      return mine;
    }

    final daily = bigger(await DailyChallenge.load(age), other['d'], 6);
    final spent = bigger(await helpers(age), other['h'], 99);
    if (!changed) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(age), jsonEncode(stars));
      await prefs.setString(
        DailyChallenge.storageKey(age),
        jsonEncode({for (final e in daily.entries) '${e.key}': e.value}),
      );
      await prefs.setString(
        _helpersKey(age),
        jsonEncode({for (final e in spent.entries) '${e.key}': e.value}),
      );
    } catch (_) {}
    return true;
  }

  static Future<List<int>> load(WarriorAge age) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString(_key(age)) ?? '[]') as List;
      return [for (final stars in saved) (stars as int).clamp(0, 3)];
    } catch (_) {
      return [];
    }
  }

  /// Keeps the best result of the stage; returns the stars it now has.
  static Future<int> record(JourneyStage stage, int stars) async {
    if (stage.daily) return DailyChallenge.record(stage, stars);
    final all = await load(stage.age);
    while (all.length < stage.number) {
      all.add(0);
    }
    all[stage.number - 1] = max(all[stage.number - 1], stars);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(stage.age), jsonEncode(all));
    } catch (_) {}
    onSaved?.call();
    return all[stage.number - 1];
  }

  static int starsOf(List<int> stars, int number) =>
      number >= 1 && number <= stars.length ? stars[number - 1] : 0;

  /// The last stage of every kingdom.
  static bool isCastle(int number) =>
      number == kingdomStart(kingdomOf(number) + 1) - 1;

  /// The first stage of a section, except a kingdom's first: a wall.
  static bool isWall(int number) =>
      number > 1 &&
      (number - 1) % sectionLength == 0 &&
      kingdomStart(kingdomOf(number)) != number;

  /// Stages behind a wall or the castle gate that open it with their stars.
  static int gateGames(int number) =>
      isCastle(number) ? sectionLength - 1 : sectionLength;

  /// Stars a wall or the castle gate asks for (0 for other stages): a wall
  /// 13 of 21, one more every four sections, up to 17; the castle gate 12 of
  /// 18 in the first kingdom, one more each kingdom, up to 16. A helper now
  /// costs a star (or an ad), so the gates ask for more.
  static int gateStars(int number) => isCastle(number)
      ? min(16, 12 + kingdomOf(number))
      : isWall(number)
      ? min(17, 13 + ((number - 1) ~/ sectionLength - 1) ~/ 4)
      : 0;

  /// Stars of the stages the gate (or wall) at [number] counts.
  static int gateEarned(List<int> stars, int number) => [
    for (var n = number - gateGames(number); n < number; n++) starsOf(stars, n),
  ].fold(0, (a, b) => a + b);

  /// [helpers]: helper stars spent at each gate (by its stage number).
  static bool stageOpen(
    List<int> stars,
    int number, [
    Map<int, int> helpers = const {},
  ]) =>
      number == 1 ||
      starsOf(stars, number - 1) > 0 &&
          gateEarned(stars, number) + (helpers[number] ?? 0) >=
              gateStars(number);

  /// Totals for the profile's journey badges and title.
  static Future<List<BadgeAward>> recordBadges(
    WarriorAge age,
    List<int> stars,
  ) async {
    final daily = await DailyChallenge.totalStars(age);
    var castles = 0, memory = 0, spies = 0, vaults = 0;
    for (var n = 1; n <= stars.length; n++) {
      final got = stars[n - 1];
      switch (JourneyStage(n, age).kind) {
        case StageKind.castle when got > 0:
          castles++;
        case StageKind.memory || StageKind.memoryOrder when got == 3:
          memory++;
        case StageKind.spy when got > 0:
          spies += 5;
        case StageKind.vault when got == 3:
          vaults++;
        default:
      }
    }
    return await ProfileStore.recordJourney(
      stars: stars.fold(daily, (a, b) => a + b),
      castles: castles,
      memoryPerfect: memory,
      spiesCaught: spies,
      vaultsPerfect: vaults,
    );
  }

  /// Helper stars: every [helperEvery] stars of the daily challenge give
  /// one, spent to make up what a wall or castle gate still lacks.
  static const helperEvery = 10;
  static String _helpersKey(WarriorAge age) => 'journey_helpers_v1_${age.name}';

  /// Forgets every journey, daily and helper star on this device (the account
  /// was deleted).
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final age in WarriorAge.values) {
        await prefs.remove(_key(age));
        await prefs.remove(DailyChallenge.storageKey(age));
        await prefs.remove(_helpersKey(age));
      }
    } catch (_) {}
  }

  /// Helper stars spent at each gate (by its stage number).
  static Future<Map<int, int>> helpers(WarriorAge age) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getString(_helpersKey(age)) ?? '{}') as Map;
      return {
        for (final e in saved.entries)
          int.parse(e.key as String): (e.value as int).clamp(0, 99),
      };
    } catch (_) {
      return {};
    }
  }

  /// Helper stars still to spend.
  static Future<int> helpersLeft(WarriorAge age) async {
    final earned = await DailyChallenge.totalStars(age) ~/ helperEvery;
    final spent = (await helpers(age)).values.fold(0, (a, b) => a + b);
    return max(0, earned - spent);
  }

  /// Spends [count] helper stars at the gate of stage [number].
  static Future<void> spendHelpers(
    WarriorAge age,
    int number,
    int count,
  ) async {
    final all = await helpers(age);
    all[number] = (all[number] ?? 0) + count;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _helpersKey(age),
        jsonEncode({for (final e in all.entries) '${e.key}': e.value}),
      );
    } catch (_) {}
    onSaved?.call();
  }

  /// The first stage without stars (where the player is now).
  static int current(List<int> stars) {
    var number = 1;
    while (starsOf(stars, number) > 0) {
      number++;
    }
    return number;
  }
}

Widget starRow(int stars, {double size = 16}) => Row(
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

/// Opens a stage's game until it closes for good: 'retry' opens a fresh
/// game (so the last try's result still reaches the caller).
Future<String?> playStageScreen(
  BuildContext context,
  JourneyStage stage,
  PlayerProfile profile,
) async {
  String? result;
  do {
    result = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(builder: (_) => stageScreen(stage, profile)),
    );
  } while (result == 'retry' && context.mounted);
  return result;
}

/// Plays a stage; true when the player asked for the next one.
Future<bool> _playStage(BuildContext context, JourneyStage stage) async {
  final profile = await ProfileStore.load();
  if (!context.mounted) return false;
  return await playStageScreen(context, stage, profile) == 'next';
}

/// The journey map: the castle picture repeated upwards, six stages each.
class JourneyScreen extends StatefulWidget {
  final WarriorAge age;
  const JourneyScreen({super.key, required this.age});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  List<int>? _stars;
  ScrollController? _scroll;

  @override
  void initState() {
    super.initState();
    GameAds.children = widget.age == WarriorAge.child;
    _reload().then((_) async {
      if (mounted) await celebrateNewTitle(context);
      await _helperTip();
    });
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// Stars of the daily challenge (they count toward the title too).
  int _daily = 0;

  /// Helper stars spent at each gate, and the ones left.
  Map<int, int> _helpers = const {};
  int _helpersLeft = 0;

  /// The player's hero, standing by the stage to play now.
  String? _hero;

  /// Walls and castle gates open so far, and the one that just opened (it
  /// sparkles).
  Set<int>? _openGates;
  int? _sparkle;

  Set<int> _gatesOpen(List<int> stars, Map<int, int> helpers) => {
    for (var n = 2; n <= stars.length + 1; n++)
      if (JourneyProgress.gateStars(n) > 0 &&
          JourneyProgress.stageOpen(stars, n, helpers))
        n,
  };

  Future<void> _reload() async {
    final stars = await JourneyProgress.load(widget.age);
    final daily = await DailyChallenge.totalStars(widget.age);
    final helpers = await JourneyProgress.helpers(widget.age);
    final left = await JourneyProgress.helpersLeft(widget.age);
    final profile = await ProfileStore.load();
    final gates = _gatesOpen(stars, helpers);
    final opened = _openGates == null
        ? null
        : gates
              .difference(_openGates!)
              .fold<int?>(null, (a, b) => max(a ?? b, b));
    if (opened != null) {
      unawaited(GameAudio.effect('gate_open'));
      Timer(const Duration(milliseconds: 2400), () {
        if (mounted && _sparkle == opened) setState(() => _sparkle = null);
      });
    }
    if (mounted) {
      setState(() {
        _openGates = gates;
        if (opened != null) _sparkle = opened;
        _hero = profile.character.asset;
        _stars = stars;
        _daily = daily;
        _helpers = helpers;
        _helpersLeft = left;
      });
    }
  }

  bool _isOpen(List<int> stars, int number) =>
      JourneyProgress.stageOpen(stars, number, _helpers);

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
      Telemetry.log('stage_start', {
        'stage': current.number,
        'age': widget.age.name,
      });
      var next = await _playStage(context, current) ? current.next : null;
      await _reload();
      final stars = _stars ?? const <int>[];
      Telemetry.log('stage_end', {
        'stage': current.number,
        'age': widget.age.name,
        'stars': JourneyProgress.starsOf(stars, current.number),
      });
      final awards = await JourneyProgress.recordBadges(widget.age, stars);
      if (!mounted) return;
      if (awards.isNotEmpty) await showBadgeAwards(context, awards);
      if (!mounted) return;
      await celebrateNewTitle(context);
      // The first win: now the hero gets a real name.
      if (!mounted) return;
      await askNameOnce(context);
      if (!mounted) return;
      // Every second stage, an ad before the map or the next stage.
      await GameAds.stageDone();
      if (!mounted) return;
      await _helperTip();
      if (next != null) await _gateTip(next);
      if (!mounted) return;
      if (next != null && !_isOpen(stars, next.number)) {
        await _gateClosed(next, stars);
        next = null;
      }
      current = next;
    }
  }

  /// Why a stage is still closed: the one before it, or the stars of a wall
  /// or the castle gate (which helper stars may make up).
  /// A parchment card explaining something new, shown once per [key].
  Future<void> _tipOnce(
    String key,
    String emoji,
    String title,
    String body,
  ) async {
    final prefsKey = 'journey_tip_v1_$key';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(prefsKey) ?? false) return;
      await prefs.setBool(prefsKey, true);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        key: ValueKey('journey-tip-$key'),
        backgroundColor: Colors.transparent,
        child: ParchmentCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 44)),
              Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton(
                key: const ValueKey('journey-tip-ok'),
                onPressed: () => Navigator.pop(context),
                style: _woodButton(),
                child: const Text('فهمت'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The first wall and the first castle gate on the way explain themselves.
  Future<void> _gateTip(JourneyStage stage) async {
    final need = JourneyProgress.gateStars(stage.number);
    if (need == 0) return;
    if (stage.isCastle) {
      await _tipOnce(
        'castle',
        '🏰',
        'باب القلعة',
        'آخر مرحلة في كل مملكة هي القلعة، ولا يُفتح بابها إلا بـ $need نجمة '
            'من الألعاب الست قبلها. اجمع نجومك جيدًا!',
      );
    } else {
      await _tipOnce(
        'wall',
        '🧱',
        'السور',
        'في نهاية كل قسم سور. يُفتح إذا جمعت $need نجمة من المراحل السبع '
            'قبله. إن نقصت نجومك فأعد مرحلة لتحسّنها، '
            'أو استعمل نجوم المساعدة 🌟.',
      );
    }
  }

  /// The first helper star explains what it is for.
  Future<void> _helperTip() async {
    if (_helpersLeft <= 0) return;
    await _tipOnce(
      'helper',
      '🌟',
      'نجمة مساعدة!',
      'كل ${JourneyProgress.helperEvery} نجوم تجمعها من تحدّي اليوم ⚡ '
          'تعطيك نجمة مساعدة. استعملها لتكمل ما ينقصك عند سور أو باب قلعة.',
    );
  }

  /// A message on parchment in the middle of the screen.
  Future<void> _notice(String emoji, String title, String body) =>
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          key: const ValueKey('journey-notice'),
          backgroundColor: Colors.transparent,
          child: ParchmentCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(emoji, style: const TextStyle(fontSize: 44)),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(body, textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton(
                  key: const ValueKey('journey-notice-ok'),
                  onPressed: () => Navigator.pop(context),
                  style: _woodButton(),
                  child: const Text('حسنًا'),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _gateClosed(JourneyStage stage, List<int> stars) async {
    await _gateTip(stage);
    if (!mounted) return;
    final number = stage.number;
    if (JourneyProgress.starsOf(stars, number - 1) == 0) {
      await _notice(
        '🔒',
        'المرحلة مغلقة',
        'أنهِ المرحلة السابقة بنجمة واحدة على الأقل.',
      );
      return;
    }
    final castle = JourneyProgress.isCastle(number);
    final need = JourneyProgress.gateStars(number);
    final have =
        JourneyProgress.gateEarned(stars, number) + (_helpers[number] ?? 0);
    final missing = need - have;
    final gate = castle ? 'باب القلعة' : 'السور';
    final games = castle ? 'الألعاب الست قبله' : 'مراحل القسم قبله';
    if (missing > _helpersLeft) {
      await _notice(
        castle ? '🏰' : '🧱',
        '$gate مغلق',
        '$gate يحتاج $need نجمة من $games، ومعك $have.\n'
            'أعد لعبة لتحسّن نجومها!'
            '${_helpersLeft > 0 ? '\nمعك $_helpersLeft 🌟 نجوم مساعدة.' : ''}'
            '\n\nكل ${JourneyProgress.helperEvery} نجوم من تحدّي اليوم = 🌟 نجمة مساعدة.',
      );
      return;
    }
    final use = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        key: const ValueKey('helper-offer'),
        backgroundColor: Colors.transparent,
        child: ParchmentCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🌟', style: TextStyle(fontSize: 40)),
              Text(
                '$gate يحتاج $need نجمة ومعك $have.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'معك $_helpersLeft نجوم مساعدة من تحدّي اليوم. '
                'تستخدم $missing منها لتفتحه؟',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: _inkButton(),
                      child: const Text('لا الآن'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const ValueKey('helper-use'),
                      onPressed: () => Navigator.pop(context, true),
                      style: _woodButton(),
                      child: Text('استخدم $missing 🌟'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (use != true) return;
    unawaited(GameAudio.effect('helper_star'));
    await JourneyProgress.spendHelpers(widget.age, number, missing);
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
    final total = (stars?.fold(0, (a, b) => a + b) ?? 0) + _daily;
    return Scaffold(
      backgroundColor: const Color(0xFF8CCBF0),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: const Color(0x8C000000),
        foregroundColor: Colors.white,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${journeyTitle(total)} • ⭐ $total'
            '${_helpersLeft > 0 ? ' • 🌟 $_helpersLeft' : ''}',
          ),
        ),
        centerTitle: true,
        // The next title and the stars still missing for it.
        bottom: stars == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(24),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    switch (nextTitle(total)) {
                      (final need, final title) =>
                        'بقي ⭐ ${need - total} للقب $title',
                      null => 'أعلى لقب في القلعة 👑',
                    },
                    key: const ValueKey('journey-next-title'),
                    style: const TextStyle(
                      color: Color(0xFFFFD86B),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
        actions: [
          IconButton(
            key: const ValueKey('journey-daily'),
            tooltip: 'تحدّي اليوم',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DailyChallengeScreen(age: widget.age),
                ),
              );
              await _reload();
              if (!context.mounted) return;
              await celebrateNewTitle(context);
              await _helperTip();
            },
            icon: const Text('⚡', style: TextStyle(fontSize: 22)),
          ),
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
                final width = min(box.maxWidth, 600.0);
                final full = width / _mapAspect;
                final current = JourneyProgress.current(stars);
                // Up to the player's castle, and one piece of the next
                // kingdom above it.
                final pieces = _MapPiece.until(kingdomOf(current) + 1);
                final last = pieces.lastIndexWhere((p) => p.castle) + 1;
                final shown = pieces.take(last + 1).toList();
                final here = shown.indexWhere(
                  (p) => p.numbers.contains(current),
                );
                double heightOf(_MapPiece p) =>
                    p.castle ? full : width / _roadAspect;
                // Opens on the player's piece.
                _scroll ??= ScrollController(
                  initialScrollOffset: max(
                    0,
                    shown
                            .take(max(0, here))
                            .fold<double>(0, (sum, p) => sum + heightOf(p)) +
                        heightOf(shown[max(0, here)]) / 2 -
                        box.maxHeight / 2,
                  ),
                );
                return Stack(
                  children: [
                    ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      padding: EdgeInsets.zero,
                      itemCount: shown.length,
                      itemBuilder: (context, index) => Center(
                        child: SizedBox(
                          width: width,
                          height: heightOf(shown[index]),
                          child: _mapPiece(shown[index], stars, width, full),
                        ),
                      ),
                    ),
                    // Soft clouds drifting over the land.
                    const Positioned.fill(child: DriftingClouds()),
                  ],
                );
              },
            ),
    );
  }

  Widget _mapPiece(
    _MapPiece piece,
    List<int> stars,
    double width,
    double full,
  ) {
    final height = piece.castle ? full : width / _roadAspect;
    final spots = piece.castle ? _castleSpots : _roadSpots;
    Offset spot(int i) => Offset(spots[i].dx * width, spots[i].dy * height);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: Image.asset(
            piece.castle
                ? 'assets/backgrounds/journey_castle.jpg'
                : 'assets/backgrounds/journey_road.jpg',
            fit: BoxFit.fill,
          ),
        ),
        // The kingdom's name where its road begins.
        if (piece.first)
          Positioned(
            top: .955 * height - 16,
            left: width * .5 - 80,
            width: 160,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xCC10192E),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: raceGold),
                ),
                child: Text(
                  'المملكة ${piece.kingdom + 1}',
                  style: const TextStyle(
                    color: raceGold,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        for (var i = 0; i < piece.numbers.length; i++)
          _node(JourneyStage(piece.numbers[i], widget.age), spot(i), stars),
        // Gold sparkles where a wall or castle gate has just opened.
        for (var i = 0; i < piece.numbers.length; i++)
          if (piece.numbers[i] == _sparkle)
            Positioned(
              left: spot(i).dx - 130,
              top: spot(i).dy - 140,
              child: const Confetti(
                size: Size(260, 220),
                colors: [Color(0xFFFFC928), Color(0xFFFFE082), Colors.white],
              ),
            ),
        // The hero waits beside the stage to play now.
        for (var i = 0; i < piece.numbers.length; i++)
          if (_hero != null &&
              piece.numbers[i] == JourneyProgress.current(stars))
            Positioned(
              left: spot(i).dx > width / 2 ? spot(i).dx - 92 : spot(i).dx + 34,
              top: spot(i).dy - 62,
              child: IgnorePointer(
                child: MapHero(
                  key: ValueKey('map-hero-${piece.numbers[i]}'),
                  asset: _hero!,
                ),
              ),
            ),
        // What a closed wall or castle gate still needs, beside it.
        for (var i = 0; i < piece.numbers.length; i++)
          if (JourneyProgress.gateStars(piece.numbers[i]) > 0 &&
              JourneyProgress.gateEarned(stars, piece.numbers[i]) +
                      (_helpers[piece.numbers[i]] ?? 0) <
                  JourneyProgress.gateStars(piece.numbers[i]))
            _gateChip(
              JourneyStage(piece.numbers[i], widget.age),
              spot(i),
              stars,
              width,
            ),
      ],
    );
  }

  Widget _node(JourneyStage stage, Offset at, List<int> stars) {
    final open = _isOpen(stars, stage.number);
    final earned = JourneyProgress.starsOf(stars, stage.number);
    final current = open && earned == 0;
    final castle = stage.kind == StageKind.castle;
    final size = castle ? 66.0 : 56.0;
    return Positioned(
      left: at.dx - size / 2,
      top: at.dy - size / 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _pulseIf(
            current,
            size,
            GestureDetector(
              key: ValueKey('stage-${stage.number}'),
              onTap: open
                  ? () => _open(stage)
                  : () => _gateClosed(stage, stars),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: open ? const Color(0xFFFFF6DE) : null,
                  // A closed stage is a dark stone with a dim gold rim.
                  gradient: open
                      ? null
                      : const RadialGradient(
                          colors: [Color(0xFF6A6F78), Color(0xFF2E3238)],
                        ),
                  border: Border.all(
                    color: current
                        ? const Color(0xFFFFC928)
                        : open
                        ? const Color(0xFFB7791F)
                        : const Color(0xFFB9A57A),
                    width: current ? 5 : 3,
                  ),
                  boxShadow: [
                    const BoxShadow(color: Colors.black45, blurRadius: 8),
                    if (current)
                      const BoxShadow(color: Color(0xCCFFC928), blurRadius: 24),
                  ],
                ),
                child: open
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            stage.kind.emoji,
                            style: TextStyle(fontSize: castle ? 22 : 18),
                          ),
                          Text(
                            '${stage.number}',
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF4A2A08),
                            ),
                          ),
                        ],
                      )
                    : Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // The game waiting there, faded to grey.
                                Opacity(
                                  opacity: .5,
                                  child: ColorFiltered(
                                    colorFilter: const ColorFilter.mode(
                                      Colors.grey,
                                      BlendMode.saturation,
                                    ),
                                    child: Text(
                                      stage.kind.emoji,
                                      style: TextStyle(
                                        fontSize: castle ? 20 : 16,
                                      ),
                                    ),
                                  ),
                                ),
                                Text(
                                  '${stage.number}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    height: 1,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFE8E2D4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Positioned(
                            right: -6,
                            bottom: -6,
                            child: CircleAvatar(
                              radius: 11,
                              backgroundColor: Color(0xFF21170D),
                              child: Icon(
                                Icons.lock,
                                size: 13,
                                color: Color(0xFFE9BD66),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          // The stars on a blurred dark pill, clear on any ground.
          if (earned > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 1,
                    ),
                    color: const Color(0x99120C06),
                    child: starRow(earned),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pulseIf(bool on, double size, Widget child) =>
      on ? PulseRing(size: size, child: child) : child;

  /// What a closed wall 🧱 or castle gate 🔒 still needs, beside its stage
  /// (on the side away from the road's next bend).
  Widget _gateChip(
    JourneyStage stage,
    Offset at,
    List<int> stars,
    double width,
  ) {
    final have =
        JourneyProgress.gateEarned(stars, stage.number) +
        (_helpers[stage.number] ?? 0);
    final left = at.dx > width / 2;
    return Positioned(
      top: at.dy - 13,
      right: left ? width - at.dx + 38 : null,
      left: left ? null : at.dx + 38,
      child: Container(
        key: ValueKey('gate-${stage.number}'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xDD10192E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFFC928)),
        ),
        child: Text(
          '${stage.isCastle ? '🔒' : '🧱'} $have/'
          '${JourneyProgress.gateStars(stage.number)} ⭐',
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
      ),
    );
  }
}

/// One piece of the map, bottom to top: a road piece for each section of a
/// kingdom, then the castle piece with its last section. [numbers] holds the
/// stage at each spot.
class _MapPiece {
  final int kingdom;
  final bool castle, first;
  final List<int> numbers;
  const _MapPiece(
    this.kingdom,
    this.numbers, {
    this.castle = false,
    this.first = false,
  });

  /// The pieces of the kingdoms before [kingdoms], in order.
  static List<_MapPiece> until(int kingdoms) => [
    for (var k = 0; k < kingdoms; k++) ..._of(k),
  ];

  static List<_MapPiece> _of(int kingdom) {
    final start = kingdomStart(kingdom);
    final sections = sectionsIn(kingdom);
    return [
      for (var p = 0; p < sections; p++)
        _MapPiece(
          kingdom,
          [
            for (var i = 0; i < sectionLength; i++)
              start + p * sectionLength + i,
          ],
          castle: p == sections - 1,
          first: p == 0,
        ),
    ];
  }
}

/// Ink on the journey's parchment cards.
const _ink = Color(0xFF3B2410);

/// Old parchment in a dark wooden rim with a thin gold line inside: the
/// stage card before a game and the result after it.
class ParchmentCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const ParchmentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFBEFD2), Color(0xFFE6CE9C)],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF6B4415), width: 3),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8)),
      ],
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: const Color(0x99C89232)),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: _ink, fontSize: 16),
      child: IconTheme.merge(
        data: const IconThemeData(color: _ink),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// The main button on a parchment card: dark wood with gold letters.
ButtonStyle _woodButton() => FilledButton.styleFrom(
  backgroundColor: const Color(0xFF5A3510),
  foregroundColor: const Color(0xFFFFE7A0),
  side: const BorderSide(color: Color(0xFFC89232), width: 2),
  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
  minimumSize: const Size(0, 48),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
);

/// The other buttons: brown ink outlines.
ButtonStyle _inkButton() => OutlinedButton.styleFrom(
  foregroundColor: _ink,
  side: const BorderSide(color: Color(0xFF8A5A22), width: 1.5),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  minimumSize: const Size(0, 48),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
);

/// What a stage holds, before it starts: its painted room on top, then the
/// game on parchment.
class _StageIntro extends StatelessWidget {
  final JourneyStage stage;
  const _StageIntro({required this.stage});

  @override
  Widget build(BuildContext context) {
    final kind = stage.kind;
    return Dialog(
      key: const ValueKey('stage-intro'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: ParchmentCard(
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 130,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        kind.picture,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -.3),
                        excludeFromSemantics: true,
                      ),
                      // The picture melts into the parchment.
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [.55, 1],
                            colors: [Color(0x00FBEFD2), Color(0xFFFBEFD2)],
                          ),
                        ),
                      ),
                      Align(
                        alignment: const Alignment(0, 1.05),
                        child: Container(
                          width: 58,
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFFFF6DE),
                            border: Border.all(
                              color: const Color(0xFFB7791F),
                              width: 3,
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black38, blurRadius: 6),
                            ],
                          ),
                          child: Text(
                            kind.emoji,
                            style: const TextStyle(fontSize: 28),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'المرحلة ${stage.number}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF8A5A22),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        kind.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 28,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(kind.description, textAlign: TextAlign.center),
                      if (kind == StageKind.castle) ...[
                        const SizedBox(height: 10),
                        Text(
                          '🟢 ${stage.easyStones} سهل • 🟡 ${stage.mediumStones} متوسط • 🔴 ${stage.hardStones} صعب',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text('⭐ ${stage.oneStar} نقطة لتنجح'),
                        Text('⭐⭐ ${stage.twoStars} • ⭐⭐⭐ ${stage.threeStars}'),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context, false),
                              style: _inkButton(),
                              child: const Text('رجوع'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              key: const ValueKey('stage-start'),
                              onPressed: () {
                                unawaited(
                                  GameAudio.effect(
                                    JourneyProgress.gateStars(stage.number) > 0
                                        ? 'gate_open'
                                        : stage.kind.entrySound,
                                  ),
                                );
                                Navigator.pop(context, true);
                              },
                              style: _woodButton(),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('ابدأ'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Three stars that pop in one after another (the earned ones in gold, the
/// middle one a little bigger).
class StarBurst extends StatefulWidget {
  final int stars;
  final double size;

  /// Sounds a ding per star (or the failing tune), then [fanfare] if set.
  final bool sound;
  final String? fanfare;
  const StarBurst({
    super.key,
    required this.stars,
    this.size = 44,
    this.sound = false,
    this.fanfare,
  });

  @override
  State<StarBurst> createState() => _StarBurstState();
}

class _StarBurstState extends State<StarBurst>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  bool _sounded = false;
  final _timers = <Timer>[];

  void _later(Duration wait, void Function() then) =>
      _timers.add(Timer(wait, then));

  void _playSounds() {
    if (_sounded || !widget.sound) return;
    _sounded = true;
    if (widget.stars == 0) {
      unawaited(GameAudio.effect('stage_fail'));
      return;
    }
    for (var i = 0; i < widget.stars; i++) {
      _later(Duration(milliseconds: 120 + i * 286), () {
        if (mounted) unawaited(GameAudio.effect('star', volume: .7 + i * .1));
      });
    }
    final fanfare = widget.fanfare;
    if (fanfare != null) {
      _later(Duration(milliseconds: 300 + widget.stars * 286), () {
        if (mounted) unawaited(GameAudio.effect(fanfare));
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playSounds();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pop.value = 1;
    } else if (!_pop.isAnimating && _pop.value == 0) {
      _pop.forward();
    }
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final row = _row();
    // Three stars on the result card: coloured paper bursts out.
    if (!widget.sound || widget.stars < 3) return row;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        row,
        const Positioned.fill(
          child: OverflowBox(
            maxWidth: 360,
            maxHeight: 300,
            child: Confetti(size: Size(360, 300)),
          ),
        ),
      ],
    );
  }

  Widget _row() => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: EdgeInsets.only(bottom: i == 1 ? widget.size * .18 : 0),
          child: ScaleTransition(
            scale: i < widget.stars
                ? CurvedAnimation(
                    parent: _pop,
                    curve: Interval(
                      i * .22,
                      (i * .22 + .5).clamp(0, 1),
                      curve: Curves.elasticOut,
                    ),
                  )
                : const AlwaysStoppedAnimation(1),
            child: Icon(
              i < widget.stars
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded,
              size: widget.size * (i == 1 ? 1.25 : 1),
              color: i < widget.stars
                  ? const Color(0xFFFFB300)
                  : const Color(0x668A5A22),
              shadows: i < widget.stars
                  ? const [Shadow(color: Color(0xAA8A5A22), blurRadius: 4)]
                  : null,
            ),
          ),
        ),
    ],
  );
}

/// The stars of a finished stage and where to go next.
class StageResultCard extends StatelessWidget {
  final JourneyStage stage;
  final int stars;
  final String hint;
  final VoidCallback onNext, onMap;

  /// The points of the stage, counted up under the stars.
  final int? score;

  /// Plays the stage again (games outside the castle).
  final VoidCallback? onRetry;
  const StageResultCard({
    super.key,
    required this.stage,
    required this.stars,
    required this.hint,
    required this.onNext,
    required this.onMap,
    this.onRetry,
    this.score,
  });

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('stage-result'),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: ParchmentCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            stage.daily
                ? '⚡ تحدّي اليوم: ${stage.kind.title}'
                : '${stage.kind.emoji} المرحلة ${stage.number}: ${stage.kind.title}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Amiri',
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            stars == 0 ? 'لم تنجح هذه المرة' : 'أحسنت!',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: stars == 0
                  ? const Color(0xFF9A3B22)
                  : const Color(0xFF2E7D32),
            ),
          ),
          StarBurst(
            stars: stars,
            sound: true,
            fanfare: stage.isCastle && !stage.daily && stars > 0
                ? 'kingdom'
                : null,
          ),
          const SizedBox(height: 4),
          if (score != null)
            TweenAnimationBuilder<int>(
              key: const ValueKey('stage-score'),
              tween: IntTween(begin: 0, end: score!),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => Text(
                '🎯 $value نقطة',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF8A5A22),
                ),
              ),
            ),
          Text(hint, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (stars > 0 && !stage.daily)
                FilledButton.icon(
                  key: const ValueKey('stage-next'),
                  onPressed: onNext,
                  style: _woodButton(),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('المرحلة التالية'),
                ),
              if (onRetry != null)
                OutlinedButton.icon(
                  key: const ValueKey('stage-retry'),
                  onPressed: onRetry,
                  style: stars == 0
                      ? OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFF5A3510),
                          foregroundColor: const Color(0xFFFFE7A0),
                          side: const BorderSide(
                            color: Color(0xFFC89232),
                            width: 2,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        )
                      : _inkButton(),
                  icon: const Icon(Icons.replay),
                  label: const Text('أعد المحاولة'),
                ),
              if (stars > 0 && !kIsWeb)
                OutlinedButton.icon(
                  key: const ValueKey('stage-share'),
                  onPressed: () => shareChallenge(
                    stars: stars,
                    title: stage.daily
                        ? 'تحدّي اليوم'
                        : 'المرحلة ${stage.number}',
                    score: score,
                  ),
                  style: _inkButton(),
                  icon: const Icon(Icons.share),
                  label: const Text('تحدَّ صديقك'),
                ),
              OutlinedButton.icon(
                key: const ValueKey('stage-map'),
                onPressed: onMap,
                style: _inkButton(),
                icon: Icon(
                  stage.daily ? Icons.arrow_forward : Icons.map_outlined,
                ),
                label: Text(stage.daily ? 'رجوع' : 'الخريطة'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Under the victory report of a question castle stage.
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
    return StageResultCard(
      stage: stage,
      stars: stars,
      hint: stars == 0
          ? 'تحتاج ${stage.oneStar} نقطة للنجمة الأولى. حاول مجددًا!'
          : stars < 3
          ? 'للنجمة التالية: ${stars == 1 ? stage.twoStars : stage.threeStars} نقطة'
          : 'ثلاث نجوم! أداء أبطال 🏆',
      onNext: onNext,
      onMap: onMap,
      score: score,
    );
  }
}

/// A stage's themed picture behind its game, darkened a little so the
/// buttons and words on top stay easy to read.
class StageBackdrop extends StatelessWidget {
  final String image;
  final Widget child;
  final double shade;

  /// Paints the same picture in another hue (the colour keeps the picture's
  /// lights and darks).
  final Color? tint;
  const StageBackdrop({
    super.key,
    required this.image,
    required this.child,
    this.shade = .25,
    this.tint,
  });

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: Image.asset(
          image,
          fit: BoxFit.cover,
          color: tint,
          colorBlendMode: tint == null ? null : BlendMode.hue,
        ),
      ),
      Positioned.fill(
        child: ColoredBox(color: Colors.black.withValues(alpha: shade)),
      ),
      Positioned.fill(child: child),
    ],
  );
}
