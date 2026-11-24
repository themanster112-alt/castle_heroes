import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import 'castle_character.dart';
import 'race_game.dart';

/// Badge tiers, shown as the frame colour of the badge art.
enum BadgeTier { bronze, silver, gold }

/// One achievement. Repeatable badges show "×N"; one-time badges show
/// progress toward [target] until earned.
class BadgeDefinition {
  final String id, title, description;
  final BadgeTier tier;
  final bool repeatable;
  final int target;

  /// Current value: the count for repeatable badges, progress otherwise.
  final int Function(PlayerStats stats) value;
  const BadgeDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.tier,
    required this.value,
    this.repeatable = false,
    this.target = 1,
  });

  String get asset => 'assets/badges/$id.png';

  /// Why the player just got it (shown in the "وسام جديد" dialog).
  String get earnedBecause => _earnedBecause[id] ?? description;
  bool earned(PlayerStats stats) => value(stats) >= (repeatable ? 1 : target);

  /// How many times it was earned (repeatable), or 1/0.
  int times(PlayerStats stats) =>
      repeatable ? value(stats) : (earned(stats) ? 1 : 0);
}

const _earnedBecause = {
  'first_win': 'ربحت أول مباراة لك! 🎉',
  'learner': 'وصلت إلى 50 إجابة صحيحة.',
  'explorer': 'أجبت إجابات صحيحة في $explorerTopics مواضيع مختلفة.',
  'trickster': 'استخدمت وسائل المساعدة الأربع كلها.',
  'streak': '5 إجابات صحيحة متتالية في مباراة واحدة!',
  'thief': 'نجحت في سرقة الغنيمة 5 مرات.',
  'online_champion': 'ربحت 5 مباريات أونلاين.',
  'no_helpers': 'ربحت مباراة دون أي وسيلة مساعدة.',
  'hard_master': 'أجبت 30 إجابة صحيحة في المستوى الصعب.',
  'scholar': 'وصلت إلى 500 إجابة صحيحة!',
  'castle_hero': 'ربحت 25 مباراة.',
  'perfect': 'ربحت مباراة دون أي خطأ أو انتهاء وقت!',
  'visitor': 'فتحت اللعبة في 3 أيام مختلفة. أهلًا بك دائمًا! 🏰',
  'journey_stars_50': 'جمعت 50 نجمة في رحلة الممالك! ⭐',
  'journey_stars_150': 'جمعت 150 نجمة في رحلة الممالك! 🌟',
  'journey_stars_300': 'جمعت 300 نجمة في رحلة الممالك! 👑',
  'castle_conqueror': 'فتحت قلعة جديدة في رحلة الممالك! 🏰',
  'spy_hunter': 'كشفت 20 جاسوسًا في رحلة الممالك! 🕵️',
  'vault_master': 'فتحت كل الخزائن من أول محاولة 3 مرات! 💰',
  'iron_memory': 'أخذت 3 نجوم في ذاكرة الحارس 5 مرات! 🧠',
  'loyal': 'فتحت اللعبة 7 أيام متتالية. أنت حارس القلعة! 🛡️',
};

/// Topics needed for "المستكشف".
const explorerTopics = 8;

/// Titles by the stars of the journey: the first one the player has passed.
const journeyTitles = [
  // About stage 30, 90, 180 and 300 at two and a half stars a stage.
  (750, 'ملك القلعة 👑'),
  (450, 'أمير القلعة'),
  (225, 'قائد القلعة'),
  (75, 'فارس القلعة'),
  (0, 'حارس القلعة'),
];
String journeyTitle(int stars) =>
    journeyTitles.firstWhere((t) => stars >= t.$1).$2;

/// The next title after [stars] and the stars it needs; null for the last.
(int, String)? nextTitle(int stars) {
  final rank = journeyRank(stars);
  if (rank >= journeyTitles.length - 1) return null;
  final next = journeyTitles[journeyTitles.length - 2 - rank];
  return (next.$1, next.$2.replaceAll(RegExp(r'\s*👑'), ''));
}

/// The rank of the title the journey stars have reached.
int journeyRank(int stars) =>
    journeyTitles.length -
    1 -
    journeyTitles.indexWhere((title) => stars >= title.$1);

/// The title of a rank, without its emoji.
String rankTitle(int rank) => journeyTitles[journeyTitles.length - 1 - rank].$2
    .replaceAll(RegExp(r'\s*👑'), '');

final badges = <BadgeDefinition>[
  BadgeDefinition(
    id: 'visitor',
    title: 'زائر القلعة',
    description: 'افتح اللعبة في 3 أيام مختلفة.',
    tier: BadgeTier.bronze,
    target: 3,
    value: (s) => s.openDays,
  ),
  BadgeDefinition(
    id: 'first_win',
    title: 'أول انتصار',
    description: 'اربح أول مباراة.',
    tier: BadgeTier.bronze,
    value: (s) => s.wins,
  ),
  BadgeDefinition(
    id: 'learner',
    title: 'المتعلّم',
    description: 'أجب 50 إجابة صحيحة.',
    tier: BadgeTier.bronze,
    target: 50,
    value: (s) => s.correct,
  ),
  BadgeDefinition(
    id: 'explorer',
    title: 'المستكشف',
    description: 'أجب إجابة صحيحة في $explorerTopics مواضيع مختلفة.',
    tier: BadgeTier.bronze,
    target: explorerTopics,
    value: (s) => s.topics.length,
  ),
  BadgeDefinition(
    id: 'trickster',
    title: 'صاحب الحيلة',
    description: 'استخدم وسائل المساعدة الأربع: القذيفة، سرقة الغنيمة، حذف إجابة، والوقت الإضافي.',
    tier: BadgeTier.bronze,
    target: 4,
    value: (s) => s.helpersTried.length,
  ),
  BadgeDefinition(
    id: 'streak',
    title: 'السلسلة الذهبية',
    description: '5 إجابات صحيحة متتالية في مباراة. تتكرر مع كل 5.',
    tier: BadgeTier.silver,
    repeatable: true,
    value: (s) => s.streakFives,
  ),
  BadgeDefinition(
    id: 'thief',
    title: 'اللص الشاطر',
    description: 'انجح في سرقة الغنيمة 5 مرات. تتكرر مع كل 5.',
    tier: BadgeTier.silver,
    repeatable: true,
    value: (s) => s.steals ~/ 5,
  ),
  BadgeDefinition(
    id: 'loyal',
    title: 'حارس الأسبوع',
    description: 'افتح اللعبة 7 أيام متتالية.',
    tier: BadgeTier.silver,
    target: 7,
    value: (s) => s.bestDayStreak,
  ),
  BadgeDefinition(
    id: 'online_champion',
    title: 'بطل الأونلاين',
    description: 'اربح 5 مباريات أونلاين.',
    tier: BadgeTier.silver,
    target: 5,
    value: (s) => s.onlineWins,
  ),
  BadgeDefinition(
    id: 'no_helpers',
    title: 'ما بيحتاج مساعدة',
    description: 'اربح مباراة دون استخدام أي وسيلة مساعدة. تتكرر.',
    tier: BadgeTier.silver,
    repeatable: true,
    value: (s) => s.noHelperWins,
  ),
  BadgeDefinition(
    id: 'hard_master',
    title: 'سيد الصعب',
    description: 'أجب 30 إجابة صحيحة في المستوى الصعب.',
    tier: BadgeTier.gold,
    target: 30,
    value: (s) => s.hardCorrect,
  ),
  BadgeDefinition(
    id: 'scholar',
    title: 'العلّامة',
    description: 'أجب 500 إجابة صحيحة.',
    tier: BadgeTier.gold,
    target: 500,
    value: (s) => s.correct,
  ),
  BadgeDefinition(
    id: 'castle_hero',
    title: 'بطل القلعة',
    description: 'اربح 25 مباراة.',
    tier: BadgeTier.gold,
    target: 25,
    value: (s) => s.wins,
  ),
  BadgeDefinition(
    id: 'perfect',
    title: 'المثالي',
    description: 'اربح مباراة دون أي إجابة خاطئة أو انتهاء وقت. تتكرر.',
    tier: BadgeTier.gold,
    repeatable: true,
    value: (s) => s.perfectWins,
  ),
  BadgeDefinition(
    id: 'iron_memory',
    title: 'ذاكرة حديدية',
    description: 'خذ 3 نجوم في ذاكرة الحارس 5 مرات.',
    tier: BadgeTier.bronze,
    target: 5,
    value: (s) => s.memoryPerfect,
  ),
  BadgeDefinition(
    id: 'spy_hunter',
    title: 'صائد الجواسيس',
    description: 'اكشف 20 جاسوسًا في رحلة الممالك.',
    tier: BadgeTier.bronze,
    target: 20,
    value: (s) => s.spiesCaught,
  ),
  BadgeDefinition(
    id: 'journey_stars_50',
    title: 'جامع النجوم',
    description: 'اجمع 50 نجمة في رحلة الممالك.',
    tier: BadgeTier.bronze,
    target: 50,
    value: (s) => s.journeyStars,
  ),
  BadgeDefinition(
    id: 'vault_master',
    title: 'فاتح الخزائن',
    description: 'افتح كل الخزائن من أول محاولة 3 مرات.',
    tier: BadgeTier.silver,
    target: 3,
    value: (s) => s.vaultsPerfect,
  ),
  BadgeDefinition(
    id: 'castle_conqueror',
    title: 'فاتح القلاع',
    description: 'افتح قلعة في رحلة الممالك. تتكرر مع كل قلعة.',
    tier: BadgeTier.silver,
    repeatable: true,
    value: (s) => s.journeyCastles,
  ),
  BadgeDefinition(
    id: 'journey_stars_150',
    title: 'كنز النجوم',
    description: 'اجمع 150 نجمة في رحلة الممالك.',
    tier: BadgeTier.silver,
    target: 150,
    value: (s) => s.journeyStars,
  ),
  BadgeDefinition(
    id: 'journey_stars_300',
    title: 'سيد النجوم',
    description: 'اجمع 300 نجمة في رحلة الممالك.',
    tier: BadgeTier.gold,
    target: 300,
    value: (s) => s.journeyStars,
  ),
];

/// Cumulative statistics across all matches of the device owner.
class PlayerStats {
  int matches = 0, wins = 0, onlineWins = 0;
  int correct = 0, wrong = 0, timedOut = 0, hardCorrect = 0;
  int bestStreak = 0, streakFives = 0, steals = 0;
  int noHelperWins = 0, perfectWins = 0;

  /// The journey ("رحلة الممالك"): stars, castles won, memory stages with
  /// three stars, spies caught (five a spy stage) and vault stages opened
  /// all at the first try.
  int journeyStars = 0, journeyCastles = 0, memoryPerfect = 0;
  int spiesCaught = 0, vaultsPerfect = 0;

  /// Days the game was opened (distinct), the current run of consecutive
  /// days, the longest run, and the last day (yyyy-mm-dd, device time).
  int openDays = 0, dayStreak = 0, bestDayStreak = 0;
  String? lastOpenDay;
  final Set<String> topics = {}, helpersTried = {};

  /// Correct answers per topic, for "favourite topic".
  final Map<String, int> topicCorrect = {};

  PlayerStats();

  int get answered => correct + wrong + timedOut;
  String? get bestTopic => topicCorrect.isEmpty
      ? null
      : (topicCorrect.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .first
            .key;

  Map<String, dynamic> toJson() => {
    'matches': matches,
    'wins': wins,
    'onlineWins': onlineWins,
    'correct': correct,
    'wrong': wrong,
    'timedOut': timedOut,
    'hardCorrect': hardCorrect,
    'bestStreak': bestStreak,
    'streakFives': streakFives,
    'steals': steals,
    'noHelperWins': noHelperWins,
    'perfectWins': perfectWins,
    'journeyStars': journeyStars,
    'journeyCastles': journeyCastles,
    'memoryPerfect': memoryPerfect,
    'spiesCaught': spiesCaught,
    'vaultsPerfect': vaultsPerfect,
    'openDays': openDays,
    'dayStreak': dayStreak,
    'bestDayStreak': bestDayStreak,
    'lastOpenDay': lastOpenDay,
    'topics': topics.toList(),
    'helpersTried': helpersTried.toList(),
    'topicCorrect': topicCorrect,
  };

  factory PlayerStats.fromJson(Map<String, dynamic> json) {
    int n(String key) => (json[key] as num?)?.toInt() ?? 0;
    return PlayerStats()
      ..matches = n('matches')
      ..wins = n('wins')
      ..onlineWins = n('onlineWins')
      ..correct = n('correct')
      ..wrong = n('wrong')
      ..timedOut = n('timedOut')
      ..hardCorrect = n('hardCorrect')
      ..bestStreak = n('bestStreak')
      ..streakFives = n('streakFives')
      ..steals = n('steals')
      ..noHelperWins = n('noHelperWins')
      ..perfectWins = n('perfectWins')
      ..journeyStars = n('journeyStars')
      ..journeyCastles = n('journeyCastles')
      ..memoryPerfect = n('memoryPerfect')
      ..spiesCaught = n('spiesCaught')
      ..vaultsPerfect = n('vaultsPerfect')
      ..openDays = n('openDays')
      ..dayStreak = n('dayStreak')
      ..bestDayStreak = n('bestDayStreak')
      ..lastOpenDay = json['lastOpenDay'] as String?
      ..topics.addAll(List<String>.from(json['topics'] as List? ?? []))
      ..helpersTried.addAll(
        List<String>.from(json['helpersTried'] as List? ?? []),
      )
      ..topicCorrect.addAll(
        (json['topicCorrect'] as Map? ?? {}).map(
          (key, value) => MapEntry(key as String, (value as num).toInt()),
        ),
      );
  }

  /// Combines this device's counters with the cloud copy: each counter takes
  /// the larger value, so syncing the same progress twice never doubles it.
  void merge(PlayerStats other) {
    int top(int a, int b) => a > b ? a : b;
    matches = top(matches, other.matches);
    wins = top(wins, other.wins);
    onlineWins = top(onlineWins, other.onlineWins);
    correct = top(correct, other.correct);
    wrong = top(wrong, other.wrong);
    timedOut = top(timedOut, other.timedOut);
    hardCorrect = top(hardCorrect, other.hardCorrect);
    bestStreak = top(bestStreak, other.bestStreak);
    streakFives = top(streakFives, other.streakFives);
    steals = top(steals, other.steals);
    noHelperWins = top(noHelperWins, other.noHelperWins);
    perfectWins = top(perfectWins, other.perfectWins);
    journeyStars = top(journeyStars, other.journeyStars);
    journeyCastles = top(journeyCastles, other.journeyCastles);
    memoryPerfect = top(memoryPerfect, other.memoryPerfect);
    spiesCaught = top(spiesCaught, other.spiesCaught);
    vaultsPerfect = top(vaultsPerfect, other.vaultsPerfect);
    openDays = top(openDays, other.openDays);
    bestDayStreak = top(bestDayStreak, other.bestDayStreak);
    // The run continues from whichever copy saw the later day.
    if ((other.lastOpenDay ?? '').compareTo(lastOpenDay ?? '') > 0) {
      lastOpenDay = other.lastOpenDay;
      dayStreak = other.dayStreak;
    }
    topics.addAll(other.topics);
    helpersTried.addAll(other.helpersTried);
    other.topicCorrect.forEach(
      (topic, count) =>
          topicCorrect[topic] = top(topicCorrect[topic] ?? 0, count),
    );
  }

  /// Counts the game being opened on [now]'s day (once per day).
  void addOpen(DateTime now) {
    String day(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final today = day(now);
    if (lastOpenDay == today) return;
    final yesterday = day(DateTime(now.year, now.month, now.day - 1));
    dayStreak = lastOpenDay == yesterday ? dayStreak + 1 : 1;
    if (dayStreak > bestDayStreak) bestDayStreak = dayStreak;
    openDays++;
    lastOpenDay = today;
  }

  /// Adds one finished match for [lane]. Returns nothing; callers compare
  /// badge counts before and after to announce new badges.
  void addMatch(RaceMatch game, int lane, {bool online = false}) {
    matches++;
    // Classic solo has no opponent, so only reaching the winning score
    // counts; a solo castle is won from RaceMatch.soloCastleWin points.
    final won = game.banks.length == 1 && !game.castle
        ? game.winner == lane
        : game.resultWinner == lane;
    correct += game.correctAnswers[lane];
    wrong += game.wrongAnswers[lane];
    timedOut += game.timedOutAnswers[lane];
    hardCorrect += game.hardCorrect[lane];
    bestStreak = bestStreak > game.bestStreak[lane]
        ? bestStreak
        : game.bestStreak[lane];
    streakFives += game.streakFives[lane];
    steals += game.steals[lane];
    topics.addAll(game.correctByCategory[lane].keys);
    game.correctByCategory[lane].forEach(
      (topic, count) =>
          topicCorrect[topic] = (topicCorrect[topic] ?? 0) + count,
    );
    if (game.cannonUsed[lane]) helpersTried.add('cannon');
    if (game.lootUsed[lane]) helpersTried.add('loot');
    if (game.eliminateUsed[lane]) helpersTried.add('eliminate');
    if (game.extendUsed[lane]) helpersTried.add('extend');
    if (won) {
      wins++;
      if (online) onlineWins++;
      if (!game.usedAnyHelper(lane)) noHelperWins++;
      if (game.wrongAnswers[lane] == 0 && game.timedOutAnswers[lane] == 0) {
        perfectWins++;
      }
    }
  }
}

/// The device owner's profile. Badges count only for this player: in solo and
/// online play always, and in a shared-device match for the side marked
/// "استخدم اسمي المحفوظ".
class PlayerProfile {
  String name;

  /// Google account photo, shown only on this device (never sent online).
  String? photoUrl;

  /// Signed in with Google on this device.
  bool google;
  WarriorAge? age;
  CastleCharacter character;
  final PlayerStats stats;
  PlayerProfile({
    this.name = '',
    this.age,
    this.character = CastleCharacter.guardian,
    this.photoUrl,
    this.google = false,
    PlayerStats? stats,
  }) : stats = stats ?? PlayerStats();

  bool get isSet => name.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'name': name,
    'age': age?.index,
    'character': character.index,
    'photoUrl': photoUrl,
    'google': google,
    'stats': stats.toJson(),
  };

  factory PlayerProfile.fromJson(Map<String, dynamic> json) => PlayerProfile(
    name: json['name'] as String? ?? '',
    age: json['age'] == null ? null : WarriorAge.values[json['age'] as int],
    character: CastleCharacter
        .values[((json['character'] as int?) ?? 0).clamp(
          0,
          CastleCharacter.values.length - 1,
        )]
        .current,
    photoUrl: json['photoUrl'] as String?,
    google: json['google'] as bool? ?? false,
    stats: PlayerStats.fromJson(
      Map<String, dynamic>.from(json['stats'] as Map? ?? {}),
    ),
  );
}

/// Earned badge ids, best first: gold, then silver, then bronze; within a
/// tier, the most often earned. The map shows the first three.
List<String> rankedBadges(PlayerStats stats) {
  final earned = [
    for (final (index, badge) in badges.indexed)
      if (badge.earned(stats)) (index, badge),
  ];
  earned.sort((a, b) {
    final tier = b.$2.tier.index.compareTo(a.$2.tier.index);
    if (tier != 0) return tier;
    final times = b.$2.times(stats).compareTo(a.$2.times(stats));
    return times != 0 ? times : a.$1.compareTo(b.$1);
  });
  return [for (final (_, badge) in earned) badge.id];
}

/// What the race map shows for a player besides the character.
class PlayerLook {
  /// Local-only Google photo; null shows the chosen character.
  final String? photoUrl;

  /// Ranked earned badge ids (see [rankedBadges]).
  final List<String> badges;

  /// The journey rank whose frame goes round the picture; null shows none.
  final int? rank;
  const PlayerLook({this.photoUrl, this.badges = const [], this.rank});

  static PlayerLook of(PlayerProfile profile) => PlayerLook(
    photoUrl: profile.photoUrl,
    badges: rankedBadges(profile.stats),
    rank: journeyRank(profile.stats.journeyStars),
  );
}

/// A badge newly earned (or earned again) by a match.
class BadgeAward {
  final BadgeDefinition badge;
  final int times;
  const BadgeAward(this.badge, this.times);
}

/// Badges whose earned count increased between two snapshots of [stats].
List<BadgeAward> newBadges(Map<String, int> before, PlayerStats after) => [
  for (final badge in badges)
    if (badge.times(after) > (before[badge.id] ?? 0))
      BadgeAward(badge, badge.times(after)),
];

Map<String, int> badgeCounts(PlayerStats stats) => {
  for (final badge in badges) badge.id: badge.times(stats),
};

class ProfileStore {
  static const _key = 'player_profile_v1';
  static const _recordedRooms = 'player_profile_rooms_v1';
  static const _unseen = 'player_badges_unseen_v1';

  /// Badges earned since the player last opened "ملفي الشخصي".
  static Future<int> unseenBadges() async {
    try {
      return (await SharedPreferences.getInstance()).getInt(_unseen) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> _addUnseen(int count) async {
    if (count == 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_unseen, (prefs.getInt(_unseen) ?? 0) + count);
    } catch (_) {}
    unseenChanged.value++;
  }

  static Future<void> clearUnseenBadges() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_unseen);
    } catch (_) {}
    unseenChanged.value++;
  }

  /// Ticks whenever the unseen count changes, so the home button refreshes.
  static final unseenChanged = ValueNotifier<int>(0);

  /// Counts today's visit and returns badges it unlocked.
  static Future<List<BadgeAward>> recordOpen([DateTime? now]) async {
    final profile = await load();
    final before = badgeCounts(profile.stats);
    profile.stats.addOpen(now ?? DateTime.now());
    await save(profile);
    final awards = newBadges(before, profile.stats);
    await _addUnseen(awards.length);
    return awards;
  }

  static Future<PlayerProfile> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return PlayerProfile();
      return PlayerProfile.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return PlayerProfile();
    }
  }

  /// Creates the profile from the first solo or online game's identity.
  /// An existing profile is never overwritten.
  static Future<void> adopt(
    String name,
    WarriorAge age,
    CastleCharacter character,
  ) async {
    final profile = await load();
    if (profile.isSet) return;
    profile
      ..name = name.trim()
      ..age = age
      ..character = character;
    await save(profile);
  }

  /// Forgets the profile, badges and counters on this device.
  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in [_key, _recordedRooms, _unseen]) {
        await prefs.remove(key);
      }
    } catch (_) {}
    unseenChanged.value++;
  }

  /// Set by the account code: copies a Google player's profile to the cloud.
  static void Function(PlayerProfile profile)? onSaved;

  static Future<void> save(PlayerProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(profile.toJson()));
    } catch (_) {}
    if (profile.google) onSaved?.call(profile);
  }

  /// Records the journey's totals (each only grows) and returns badges they
  /// unlocked.
  static Future<List<BadgeAward>> recordJourney({
    required int stars,
    required int castles,
    required int memoryPerfect,
    required int spiesCaught,
    required int vaultsPerfect,
  }) async {
    final profile = await load();
    final before = badgeCounts(profile.stats);
    final rankBefore = journeyRank(profile.stats.journeyStars);
    profile.stats.merge(
      PlayerStats()
        ..journeyStars = stars
        ..journeyCastles = castles
        ..memoryPerfect = memoryPerfect
        ..spiesCaught = spiesCaught
        ..vaultsPerfect = vaultsPerfect,
    );
    // A new title dresses the hero at once (boy or girl as before).
    final rank = journeyRank(profile.stats.journeyStars);
    if (rank > rankBefore && profile.character.rank < rank) {
      profile.character = CastleCharacter.heroes.firstWhere(
        (c) => c.rank == rank && c.girl == profile.character.girl,
        orElse: () => profile.character,
      );
    }
    await save(profile);
    final awards = newBadges(before, profile.stats);
    await _addUnseen(awards.length);
    return awards;
  }

  /// Records a finished match for [lane] and returns badges it unlocked.
  /// [matchKey] (room code + seed) prevents counting an online match twice.
  static Future<List<BadgeAward>> recordMatch(
    RaceMatch game,
    int lane, {
    String? matchKey,
  }) async {
    final profile = await load();
    if (matchKey != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final rooms = prefs.getStringList(_recordedRooms) ?? [];
        if (rooms.contains(matchKey)) return const [];
        await prefs.setStringList(_recordedRooms, [
          ...rooms.length > 200 ? rooms.sublist(rooms.length - 200) : rooms,
          matchKey,
        ]);
      } catch (_) {}
    }
    final before = badgeCounts(profile.stats);
    profile.stats.addMatch(game, lane, online: matchKey != null);
    await save(profile);
    final awards = newBadges(before, profile.stats);
    await _addUnseen(awards.length);
    return awards;
  }
}
