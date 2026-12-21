import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'antonym_game.dart';
import 'journey.dart';
import 'king_message.dart';
import 'memory_game.dart';
import 'memory_order_game.dart';
import 'motion.dart';
import 'color_sort_game.dart';
import 'mystery_picture.dart';
import 'ordering_game.dart';
import 'player_profile.dart';
import 'plural_game.dart';
import 'race_game.dart';
import 'reminders.dart';
import 'spy_game.dart';
import 'sum_target_game.dart';
import 'true_false_game.dart';
import 'vault_game.dart';
import 'arrow_game.dart';
import 'word_game.dart';

/// "تحدّي اليوم": one game of the journey a day, the same for every player
/// that day. Only the first try counts; Friday's question castle counts
/// double. The stars join the journey stars (titles), and days in a row make
/// a streak that forgives one missed day each week.
abstract final class DailyChallenge {
  static String _key(WarriorAge age) => 'daily_stars_v1_${age.name}';
  static String storageKey(WarriorAge age) => _key(age);

  /// The day as a number (days since 1970, local calendar).
  static int dayNumber(DateTime time) =>
      DateTime.utc(time.year, time.month, time.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  static DateTime _dateOf(int day) => DateTime.fromMillisecondsSinceEpoch(
    day * Duration.millisecondsPerDay,
    isUtc: true,
  );

  /// The game of each weekday: Saturday the two memory games by turns, Sunday spy, Monday true or
  /// false, Tuesday mystery picture, Wednesday vault, Thursday ordering and
  /// king's message by turns, Friday the question castle.
  static StageKind kindOf(int day, [WarriorAge age = WarriorAge.adult]) =>
      switch (_dateOf(day).weekday) {
        DateTime.saturday =>
          (day ~/ 7).isEven ? StageKind.memory : StageKind.memoryOrder,
        DateTime.sunday => StageKind.spy,
        DateTime.monday =>
          (day ~/ 7).isEven ? StageKind.trueFalse : StageKind.sumTarget,
        DateTime.tuesday => StageKind.eagleEye,
        // Children have no plurals: the antonyms take the day.
        DateTime.wednesday =>
          age == WarriorAge.child ? StageKind.antonyms : StageKind.plurals,
        DateTime.thursday =>
          (day ~/ 7).isEven ? StageKind.ordering : StageKind.message,
        _ => StageKind.castle,
      };

  /// The day's stage: the journey stage of that kind at a middle level.
  static JourneyStage stageOf(int day, WarriorAge age) {
    final kind = kindOf(day, age);
    // Middle hardness; ordering and the spy a step harder.
    final level = switch (kind) {
      StageKind.ordering || StageKind.spy => 2,
      _ => 1,
    };
    return JourneyStage.sample(kind, level, age, seed: day * 7919 + 17);
  }

  static bool doubled(int day) => kindOf(day) == StageKind.castle;

  /// Stars of each played day (Friday already doubled).
  static Future<Map<int, int>> load(WarriorAge age) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(
        prefs.getString(_key(age)) ?? '{}',
      ) as Map<String, dynamic>;
      return {
        for (final entry in saved.entries)
          int.parse(entry.key): (entry.value as int).clamp(0, 6),
      };
    } catch (_) {
      return {};
    }
  }

  /// The first try of the day counts; later tries only play.
  static Future<int> record(JourneyStage stage, int stars) async {
    final day = (stage.seed! - 17) ~/ 7919;
    final all = await load(stage.age);
    if (all.containsKey(day)) return all[day]!;
    all[day] = stars * (doubled(day) ? 2 : 1);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(stage.age),
        jsonEncode({for (final e in all.entries) '${e.key}': e.value}),
      );
    } catch (_) {}
    JourneyProgress.onSaved?.call();
    unawaited(Reminders.dailyPlayed());
    return all[day]!;
  }

  static Future<int> totalStars(WarriorAge age) async =>
      (await load(age)).values.fold<int>(0, (a, b) => a + b);

  /// Days played in a row up to today (or yesterday, while today is still
  /// open). One missed day a week (Saturday to Friday) is forgiven.
  static int streak(Iterable<int> played, int today) {
    final days = played.toSet();
    var day = days.contains(today) ? today : today - 1;
    var count = 0;
    final forgiven = <int>{};
    while (true) {
      if (days.contains(day)) {
        count++;
      } else {
        // Saturday starts the week: day 2 (1970-01-03) was a Saturday.
        final week = (day - 2) ~/ 7;
        if (count == 0 || forgiven.contains(week) || !days.contains(day - 1)) {
          break;
        }
        forgiven.add(week);
      }
      day--;
    }
    return count;
  }
}

/// Plays a journey stage screen (shared with the map).
Widget stageScreen(JourneyStage stage, PlayerProfile profile) =>
    switch (stage.kind) {
      StageKind.castle => CastleRaceScreen(
        names: [profile.name],
        ages: [stage.age],
        characters: [profile.character],
        stage: stage,
      ),
      StageKind.memory => MemoryGameScreen(stage: stage),
      StageKind.memoryOrder => MemoryOrderScreen(stage: stage),
      StageKind.sumTarget => SumTargetScreen(stage: stage),
      StageKind.trueFalse => TrueFalseScreen(stage: stage),
      StageKind.eagleEye => MysteryPictureScreen(stage: stage),
      StageKind.ordering => OrderingScreen(stage: stage),
      StageKind.message => KingMessageScreen(stage: stage),
      StageKind.spy => SpyScreen(stage: stage),
      StageKind.vault => VaultScreen(stage: stage),
      StageKind.plurals => PluralScreen(stage: stage),
      StageKind.antonyms => AntonymScreen(stage: stage),
      StageKind.arrows => ArrowScreen(stage: stage),
      StageKind.words => WordGameScreen(stage: stage),
      StageKind.colorSort => ColorSortScreen(stage: stage),
    };

const _weekNames = [
  'السبت',
  'الأحد',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
];

/// Today's challenge, this week's days and the streak.
class DailyChallengeScreen extends StatefulWidget {
  final WarriorAge age;

  /// For tests: the day instead of today.
  final DateTime? now;
  const DailyChallengeScreen({super.key, required this.age, this.now});
  @override
  State<DailyChallengeScreen> createState() => _DailyChallengeScreenState();
}

class _DailyChallengeScreenState extends State<DailyChallengeScreen> {
  Map<int, int>? _played;
  Timer? _tick;

  int get _today => DailyChallenge.dayNumber(widget.now ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _reload();
    // The countdown to the next challenge.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    final played = await DailyChallenge.load(widget.age);
    if (mounted) setState(() => _played = played);
  }

  Future<void> _play() async {
    final profile = await ProfileStore.load();
    if (!mounted) return;
    final stage = DailyChallenge.stageOf(_today, widget.age);
    await playStageScreen(context, stage, profile);
    await _reload();
    // The daily stars count toward the titles.
    final stars = await JourneyProgress.load(widget.age);
    final awards = await JourneyProgress.recordBadges(widget.age, stars);
    if (!mounted || awards.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          '🏅 ${awards.map((a) => a.badge.title).join('، ')}',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  String _untilTomorrow() {
    final now = widget.now ?? DateTime.now();
    final left = DateTime(now.year, now.month, now.day + 1).difference(now);
    final hours = left.inHours, minutes = left.inMinutes % 60;
    return hours > 0 ? '$hours ساعة و$minutes دقيقة' : '$minutes دقيقة';
  }

  @override
  Widget build(BuildContext context) {
    final played = _played;
    final today = _today;
    final kind = DailyChallenge.kindOf(today, widget.age);
    final done = played?.containsKey(today) ?? false;
    final streak = played == null
        ? 0
        : DailyChallenge.streak(played.keys, today);
    // Saturday of this week.
    final saturday = today - (today - 2) % 7;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: floatingBar(title: const Text('⚡ تحدّي اليوم')),
      body: StageBackdrop(
        image: 'assets/backgrounds/journey_world.jpg',
        shade: .55,
        child: played == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16 + MediaQuery.paddingOf(context).top + 40,
                  16,
                  16,
                ),
                children: [
                  Text(
                    streak > 0
                        ? '🔥 $streak ${streak == 1 ? 'يوم' : 'أيام'} متتالية'
                        : '🔥 ابدأ سلسلتك اليوم!',
                    key: const ValueKey('daily-streak'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, color: raceGold),
                  ),
                  const SizedBox(height: 12),
                  _WeekStrip(
                    saturday: saturday,
                    today: today,
                    played: played,
                    age: widget.age,
                  ),
                  const SizedBox(height: 10),
                  _HelperProgress(
                    total: played.values.fold(0, (a, b) => a + b),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xF010192E),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: raceGold, width: 2),
                    ),
                    child: Column(
                      children: [
                        Text(kind.emoji, style: const TextStyle(fontSize: 52)),
                        Text(
                          kind.title,
                          style: const TextStyle(fontSize: 26, color: raceGold),
                        ),
                        if (DailyChallenge.doubled(today))
                          const Text(
                            '⭐ تحدّي الجمعة الكبير: النجوم مضاعفة!',
                            style: TextStyle(color: Color(0xFFFFD36B)),
                          ),
                        const SizedBox(height: 6),
                        Text(kind.description, textAlign: TextAlign.center),
                        const SizedBox(height: 6),
                        const Text(
                          'التحدّي نفسه لكل اللاعبين اليوم، والمحاولة الأولى فقط تُحسب.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.white70),
                        ),
                        const SizedBox(height: 14),
                        if (done) ...[
                          Text(
                            'نتيجتك اليوم: ${played[today]} ⭐',
                            key: const ValueKey('daily-result'),
                            style: const TextStyle(fontSize: 20),
                          ),
                          Text(
                            'التحدّي القادم بعد ${_untilTomorrow()}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            key: const ValueKey('daily-replay'),
                            onPressed: _play,
                            icon: const Icon(Icons.replay),
                            label: const Text('العب للتسلية'),
                          ),
                        ] else
                          FilledButton.icon(
                            key: const ValueKey('daily-play'),
                            onPressed: _play,
                            style: FilledButton.styleFrom(
                              backgroundColor: raceGold,
                              foregroundColor: const Color(0xFF21170D),
                              textStyle: const TextStyle(fontSize: 20),
                            ),
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('ابدأ التحدّي'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Saturday to Friday: the game of each day and its stars.
class _WeekStrip extends StatelessWidget {
  final int saturday, today;
  final Map<int, int> played;
  final WarriorAge age;
  const _WeekStrip({
    required this.saturday,
    required this.today,
    required this.played,
    required this.age,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < 7; i++)
        Expanded(child: _day(saturday + i, _weekNames[i])),
    ],
  );

  Widget _day(int day, String name) {
    final stars = played[day];
    final isToday = day == today;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isToday ? const Color(0x55FFC928) : const Color(0xCC10192E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isToday ? raceGold : Colors.white24),
      ),
      child: Column(
        children: [
          FittedBox(child: Text(name, style: const TextStyle(fontSize: 11))),
          Text(
            DailyChallenge.kindOf(day, age).emoji,
            style: const TextStyle(fontSize: 18),
          ),
          Text(
            stars != null
                ? '$stars⭐'
                : day < today
                ? '—'
                : '',
            style: const TextStyle(fontSize: 11, color: raceGold),
          ),
        ],
      ),
    );
  }
}

/// The streak on the home screen button (0 hides it).
Future<int> dailyStreak(WarriorAge age, {DateTime? now}) async {
  final played = await DailyChallenge.load(age);
  return DailyChallenge.streak(
    played.keys,
    DailyChallenge.dayNumber(now ?? DateTime.now()),
  );
}

/// Whether today's challenge waits (for a dot on the button).
Future<bool> dailyWaiting(WarriorAge age, {DateTime? now}) async =>
    !(await DailyChallenge.load(age))
        .containsKey(DailyChallenge.dayNumber(now ?? DateTime.now()));

/// How near the next helper star is: every ten daily stars give one, to
/// spend at a wall or castle gate of the journey.
class _HelperProgress extends StatelessWidget {
  final int total;
  const _HelperProgress({required this.total});

  @override
  Widget build(BuildContext context) {
    const every = JourneyProgress.helperEvery;
    final part = total % every;
    return Container(
      key: const ValueKey('daily-helpers'),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: const Color(0xCC10192E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x99FFC928)),
      ),
      child: Column(
        children: [
          Text(
            '🌟 $part/$every للنجمة المساعدة القادمة',
            style: const TextStyle(
              color: Color(0xFFFFE7A0),
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: part / every,
              minHeight: 8,
              backgroundColor: Colors.white12,
              color: const Color(0xFFFFC928),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'نجمة المساعدة تكمّل ما ينقصك عند سور أو باب قلعة في رحلة الممالك.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}
