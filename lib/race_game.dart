import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'player_profile.dart';
import 'motion.dart';
import 'profile_screen.dart';
import 'question_history.dart';
import 'stretch_image.dart';
import 'question_scroll.dart';
import 'tutorial.dart';
import 'victory.dart';
import 'menu_audio.dart';
import 'ads.dart';
import 'castle_board.dart';
import 'castle_character.dart';
import 'helper_announcement.dart';
import 'journey.dart';
import 'sections.dart';

const raceGold = Color(0xFFE9BD66);

enum WarriorAge { child, adult }

class RaceQuestion {
  final String id, text;
  final String category;
  final List<String> options;
  final int answer, number;
  final int? level;
  final String? flagUrl;

  /// Short fact shown after answering, when the reviewed batch provides one.
  final String? explanation;
  double get imageHeight =>
      flagAsset?.startsWith('assets/question_photos/') == true ? 180 : 75;
  String? get flagAsset {
    // Picture questions reference bundled files directly.
    if (flagUrl?.startsWith('assets/question_photos/') == true ||
        flagUrl?.startsWith('assets/flags/') == true) {
      return flagUrl;
    }
    final uri = Uri.tryParse(flagUrl ?? '');
    if (uri == null) return null;
    if (uri.host == 'flagcdn.com') {
      final file = uri.pathSegments.lastOrNull;
      const bundled = {
        'ae',
        'au',
        'bd',
        'br',
        'bt',
        'ca',
        'cn',
        'de',
        'dz',
        'eg',
        'fr',
        'id',
        'in',
        'iq',
        'it',
        'jo',
        'jp',
        'kr',
        'lb',
        'ly',
        'ma',
        'no',
        'pk',
        'ps',
        'qa',
        'ru',
        'sa',
        'sd',
        'sk',
        'sy',
        'tn',
        'tr',
        'ye',
      };
      if (file != null &&
          file.endsWith('.png') &&
          bundled.contains(file.substring(0, file.length - 4))) {
        return 'assets/flags/$file';
      }
    }
    if (uri.host == 'upload.wikimedia.org') {
      const countries = {
        'Canada': 'ca',
        'Egypt': 'eg',
        'Turkey': 'tr',
        'Saudi_Arabia': 'sa',
        'Brazil': 'br',
        'France': 'fr',
        'Germany': 'de',
        'Japan': 'jp',
        'Tunisia': 'tn',
        'India': 'in',
      };
      final file = uri.pathSegments.lastOrNull;
      for (final entry in countries.entries) {
        if (file == 'Flag_of_${entry.key}.svg') {
          return 'assets/flags/${entry.value}.png';
        }
      }
    }
    return null;
  }

  RaceQuestion({
    required this.id,
    required this.text,
    required this.options,
    required this.answer,
    required this.number,
    this.level,
    this.flagUrl,
    this.category = 'ثقافة عامة',
    this.explanation,
  });
  factory RaceQuestion.fromJson(Map<String, dynamic> data) => RaceQuestion(
    id: data['id'].toString(),
    text: data['question'] as String,
    options: List<String>.from(data['options'] as List),
    answer: data['correctOptionIndex'] as int,
    number: int.parse((data['questionNumber'] ?? data['id']).toString()),
    flagUrl: data['flagUrl'] as String?,
    level: int.tryParse('${data['level']}'),
    category: (data['category'] as String?) ?? 'ثقافة عامة',
    explanation: data['explanation'] as String?,
  );

  /// Display order of the options. Indices stay original, so answers,
  /// online commands and Firestore rules are unaffected by shuffling.
  List<int> optionOrder(int salt) {
    var hash = salt % 2147483647;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) % 2147483647;
    }
    return List.generate(options.length, (i) => i)..shuffle(Random(hash));
  }

  /// Identity used to avoid repeats. Picture questions may share one prompt
  /// (every flag asks the same thing), so the image is part of it.
  /// tools/publish_online_catalog.cjs must compute the same string.
  late final String normalizedText =
      text
          .replaceAll(RegExp(r'[\s\u064B-\u065F\u0640؟?!.,،]'), '')
          .toLowerCase() +
      (flagUrl == null ? '' : '#$flagUrl');

  /// "From which country is this company?" questions are many in the brands
  /// and cars sections; a match limits how often they come (see
  /// [RaceMatch.selectionCandidates]).
  late final bool isOrigin =
      (category == 'ماركات وشركات' || category == 'السيارات') &&
      (text.contains('دولة') || text.contains('بلد'));
}

/// Reminds [lane] of the point helpers still in hand, before choosing a stone
/// ("حذف إجابة" and "وقت إضافي" show on the question itself).
String? helperReminder(RaceMatch game, int lane) {
  final ready = [
    if (game.unlocked[lane] && !game.cannonUsed[lane])
      'القذيفة 💣 (اضغطها قبل اختيار القطعة)',
    if (game.banks.length > 1 &&
        game.scores[lane] >= 50 &&
        !game.lootUsed[lane])
      'سرقة الغنيمة عند خطأ الخصم',
  ];
  return ready.isEmpty ? null : '🎒 مساعداتك: ${ready.join(' • ')}';
}

/// The earned cannon is offered on every stone tap once this many stones (or
/// fewer) are left, so a player does not finish the castle without it.
const cannonOfferStonesLeft = 4;

bool offersCannon(RaceMatch game) =>
    game.castle &&
    game.winner == null &&
    !game.inTiebreak &&
    game.current == null &&
    game.unlocked[game.team] &&
    !game.cannonUsed[game.team] &&
    !game.cannonArmed &&
    game.stoneTotal - game.usedStones[game.team].length <=
        cannonOfferStonesLeft;

/// Asks whether to fire the cannon on the coming question (5 s, then no).
Future<bool> askCannon(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const HelperConfirm(
        title: 'هل ترغب باستخدام القذيفة المضاعفة 💣؟',
        text: 'بإمكانك مضاعفة نقاط السؤال عند الإجابة الصحيحة، لكن تخسر النقاط إذا أجبت خطأ.',
      ),
    ) ??
    false;

/// "استسلام": asks first (5 s, then no).
Future<bool> askSurrender(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const HelperConfirm(
        key: ValueKey('surrender-confirm'),
        title: 'هل ترغب بالاستسلام الآن؟',
        text: 'تنتهي المباراة ويأخذ خصمك مفاتيح القلعة.',
      ),
    ) ??
    false;

/// The words after a surrender, before the victory screen.
Future<void> showSurrenderMessage(BuildContext context, String text) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('surrender-message'),
        content: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );

/// The flag button on the castle path (under the emoji button online), for a
/// player who may surrender.
Widget surrenderButton(VoidCallback onPressed) => Material(
  color: const Color(0xD910192E),
  shape: const StadiumBorder(side: BorderSide(color: Colors.white54)),
  child: InkWell(
    key: const ValueKey('surrender'),
    customBorder: const StadiumBorder(),
    onTap: onPressed,
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('🏳️', style: TextStyle(fontSize: 22)),
          SizedBox(width: 8),
          Text('استسلام', style: TextStyle(fontSize: 18, color: Colors.white)),
        ],
      ),
    ),
  ),
);

/// Announces each point helper the moment a player earns it: the cannon at
/// [RaceMatch.unlockScore], then the loot at 50 (only with an opponent).
/// [announced] remembers what was already shown in this match.
Future<void> announceUnlockedHelpers(
  BuildContext context,
  RaceMatch game,
  List<String> names,
  Set<String> announced,
) async {
  for (var lane = 0; lane < game.banks.length; lane++) {
    final side = lane == 0 ? 'blue' : 'red';
    if (game.unlocked[lane] &&
        !game.cannonUsed[lane] &&
        announced.add('cannon$lane')) {
      if (!context.mounted) return;
      await showHelperAnnouncement(
        context,
        player: names[lane],
        title: 'صار بإمكان ${names[lane]} استخدام',
        helper: 'القذيفة المضاعفة 💣',
        note: 'اضغطها قبل اختيار القطعة لمضاعفة النقاط',
        asset: 'assets/helpers/cannon_$side.png',
      );
    }
    if (game.banks.length > 1 &&
        game.scores[lane] >= 50 &&
        !game.lootUsed[lane] &&
        announced.add('loot$lane')) {
      if (!context.mounted) return;
      await showHelperAnnouncement(
        context,
        player: names[lane],
        title: 'صار بإمكان ${names[lane]} استخدام',
        helper: 'سرقة الغنيمة',
        note: 'عندما يخطئ الخصم، تستطيع الإجابة عن سؤاله',
        asset: 'assets/helpers/loot_$side.png',
      );
    }
  }
}

class QuestionBank {
  final List<RaceQuestion> questions;
  final bool offline;
  QuestionBank(this.questions, {this.offline = false});
}

class QuestionRepository {
  const QuestionRepository();

  /// The files bundled in this app (null if the list cannot be read).
  static Future<Set<String>?>? _assets;
  // (async/await, not .catchError: once loaded, the manifest comes back as
  // a SynchronousFuture, whose catchError never completes.)
  @visibleForTesting
  static Future<Set<String>?> bundledAssets() => _assets ??= () async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets().toSet();
    } catch (_) {
      return null;
    }
  }();
  static String collection(WarriorAge age) =>
      age == WarriorAge.child ? 'children_questions' : 'adults_questions';

  /// The banks as static files on the website (tools/publish_bank_files.cjs):
  /// a small manifest names the current file of each bank.
  static const banksUrl = 'https://castleheroes.web.app/banks/';

  /// Banks loaded in this session (one manifest check per start).
  static final _session = <WarriorAge, QuestionBank>{};

  /// Tests: forget the banks of this session.
  @visibleForTesting
  static void resetSession() => _session.clear();

  /// The bank of [age]: the copy kept on the device while the website's
  /// manifest names the same file, else the new file (downloaded once and
  /// kept); without a connection the kept copy, and the app's own bundled
  /// bank only when nothing was ever downloaded.
  Future<QuestionBank> load(WarriorAge age) async {
    if (_session[age] case final bank?) return bank;
    final bank = await _load(age);
    if (!bank.offline) _session[age] = bank;
    return bank;
  }

  Future<QuestionBank> _load(WarriorAge age) async {
    final name = collection(age);
    final part = age == WarriorAge.child ? 'children' : 'adults';
    final key = 'bank_cache_v1_$part';
    SharedPreferences? prefs;
    Map<String, dynamic>? kept;
    try {
      prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw != null) kept = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {}
    try {
      List? rows;
      try {
        final manifest = await http
            .get(Uri.parse('${banksUrl}manifest.json'))
            .timeout(const Duration(seconds: 8));
        if (manifest.statusCode != 200) {
          throw StateError('manifest ${manifest.statusCode}');
        }
        final file =
            (jsonDecode(utf8.decode(manifest.bodyBytes)) as Map)[part]
                as String;
        if (kept?['file'] == file) {
          rows = kept!['questions'] as List;
        } else {
          final response = await http
              .get(Uri.parse('$banksUrl$file'))
              .timeout(const Duration(seconds: 20));
          if (response.statusCode != 200) {
            throw StateError('bank ${response.statusCode}');
          }
          rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
          if (rows.length < 50) throw StateError('Short bank');
          try {
            await prefs?.setString(
              key,
              jsonEncode({'file': file, 'questions': rows}),
            );
          } catch (_) {}
        }
      } catch (_) {
        // No connection: the copy kept from an earlier download.
        rows = kept?['questions'] as List?;
      }
      if (rows == null || rows.isEmpty) throw StateError('No bank');
      final questions = [
        for (final row in rows)
          RaceQuestion.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
      // A picture this version of the app does not carry (a newer bank on an
      // older app): the question is left out rather than shown without it.
      final bundled = await bundledAssets();
      if (bundled != null) {
        questions.removeWhere(
          (q) =>
              q.flagUrl?.startsWith('assets/') == true &&
              !bundled.contains(q.flagUrl),
        );
      }
      return QuestionBank(questions);
    } catch (_) {
      final data =
          jsonDecode(await rootBundle.loadString('data/$name.json')) as List;
      return QuestionBank(
        data
            .map((e) => RaceQuestion.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        offline: true,
      );
    }
  }
}

/// One shared ledger per match, including questions answered incorrectly.
class RaceMatch {
  static const questionSeconds = 20;
  final categoryHistory = <String>[];
  final categoryCounts = <String, int>{};

  /// Whether each question of this match was a company-origin question.
  final originHistory = <bool>[];
  static const originGap = 6, originMostPerMatch = 2;

  /// Small sections that are never forced into a match: the category balance
  /// does not pull them in, they only join a pick now and then (one chance
  /// in [optionalOdds] for each).
  static const optionalCategories = {'ماركات وشركات', 'السيارات'};
  static const optionalOdds = 25;
  static const stationCount = 14;

  /// The quick match (tournaments): no easy stones, and 5 medium (5-9) plus 4
  /// hard (10-13) ones, nine in all. The castle picture is the same; the
  /// other stones carry no marker and are never played.
  static const quickStones = {5, 6, 7, 8, 9, 10, 11, 12, 13};
  final bool quick;

  /// Stones each player plays in this match.
  int get stoneTotal => quick ? quickStones.length : stationCount;

  /// Whether [stone] is played in this match.
  bool stoneInPlay(int stone) => !quick || quickStones.contains(stone);
  static const winningScore = 280, unlockScore = 150;
  static const surpriseBonus = 10;
  final List<List<RaceQuestion>> banks;
  final Random random;
  late final List<Map<RaceQuestion, int>> _levels;
  final usedIds = <String>{}, usedTexts = <String>{};
  late final List<int> scores, steps;
  late final List<int> correctAnswers, wrongAnswers, timedOutAnswers;

  /// Per-lane match statistics for the player profile and badges.
  late final List<int> hardCorrect, bestStreak, streakFives, steals, _streak;
  late final List<Map<String, int>> correctByCategory;
  late final List<List<int>> answeredCounts;
  late final List<bool> unlocked,
      cannonUsed,
      lootUsed,
      eliminateUsed,
      extendUsed;

  /// The wrong option removed by "حذف إجابة" for the current question.
  int? eliminated;

  /// Online keeps the loot after an elimination (the server rules decide the
  /// phase), and hides the removed answer from the opponent instead.
  final bool lootAfterEliminate;

  /// Online keeps the loot offer on a wrong tiebreak answer (the server
  /// rules cannot afford the extra check on the answer path).
  final bool lootInTiebreak;

  /// Castle mode: each of a player's 14 stones (castle pieces) is played
  /// once; the match ends when nobody can play and the higher score wins
  /// (there is no early finish at [winningScore]). Levels open by stones
  /// used, so timing out never locks a player out.
  final bool castle;

  /// Two-player castle: a tie after all pieces goes to "سؤال الحسم" rounds
  /// (locally and online).
  final bool tiebreak;

  /// Answers given in the tiebreak; a round is one answer per player.
  int tiebreakAnswers = 0;
  static const tiebreakRounds = 3;

  /// Castle mode: stones played per lane, in order.
  late final List<List<int>> usedStones;

  /// Castle mode: per lane, stone -> answered correctly by its owner.
  late final List<Map<int, bool>> stoneResults;

  /// A solo castle counts as conquered (a win) from this score.
  static const soloCastleWin = 200;

  /// A journey stage: the level of each of the 14 stones (stone 1 first)
  /// instead of the usual 3 easy, 6 medium and 5 hard.
  final List<int>? stoneLevels;

  /// A journey stage's score for one star (the solo castle win).
  final int? soloTarget;
  int get soloWin => soloTarget ?? soloCastleWin;

  /// The level of [stone] in this match.
  int levelOfStone(int stone) =>
      stoneLevels?.elementAtOrNull(stone - 1) ?? stoneLevel(stone);

  /// Stones of [level] in this castle.
  int stonesOfLevel(int level) =>
      [for (var stone = 1; stone <= stationCount; stone++) stone]
          .where((stone) => levelOfStone(stone) == level)
          .length;

  /// Medium stones to play before the hard ones open.
  int get mediumToOpenHard =>
      min(3, stoneLevels == null ? 3 : stonesOfLevel(2));
  late final List<int> surpriseStones;
  late final List<bool> surpriseClaimed;
  int? selectedStone;
  bool surpriseQuestion = false;
  int team = 0;
  RaceQuestion? current;

  /// [winner] of a match abandoned too early to have one (online forfeit).
  static const noWinner = -1;

  /// The match ended because a player did not choose in time (online): no
  /// badges are earned from it.
  bool forfeited = false;
  bool get incomplete => winner == noWinner;

  /// From this score a player may surrender on their turn (with an opponent).
  static const surrenderScore = 110;

  /// The lane that surrendered; its opponent won.
  int? surrenderedBy;

  bool canSurrender(int lane) =>
      banks.length > 1 &&
      winner == null &&
      !inTiebreak &&
      current == null &&
      team == lane &&
      scores[lane] >= surrenderScore;

  bool surrender(int lane) {
    if (!canSurrender(lane)) return false;
    surrenderedBy = lane;
    winner = 1 - lane;
    feedback = 'استسلم اللاعب وسلّم مفاتيح القلعة لخصمه.';
    return true;
  }

  int? winner, chosenLevel, wrongOption;
  bool answered = false, cannonArmed = false, lootPending = false;
  String feedback = '';

  /// The question answered last turn; online play shows its explanation
  /// while the next player chooses, since the result phase is brief.
  RaceQuestion? previous;
  int get opponent => (team + 1) % banks.length;
  int get answeringTeam => lootPending ? opponent : team;
  int get questionPoints => (chosenLevel ?? 1) * 10;

  /// Salt for option shuffling; online matches pass the room seed so both
  /// devices show the same order.
  final int optionSalt;

  /// Normalized texts of questions shown in earlier matches, oldest first.
  /// Unseen questions are preferred so players meet new ones first.
  final List<String> seenBefore;
  late final Map<String, int> _seenAge = {
    for (var i = 0; i < seenBefore.length; i++) seenBefore[i]: i,
  };
  final void Function(RaceQuestion question)? onQuestionShown;

  List<int> get currentOptionOrder =>
      current?.optionOrder(optionSalt) ?? const [];

  RaceMatch(
    this.banks, {
    Random? random,
    int? optionSalt,
    this.seenBefore = const [],
    this.onQuestionShown,
    this.castle = false,
    this.tiebreak = false,
    this.lootInTiebreak = false,
    this.lootAfterEliminate = false,
    this.stoneLevels,
    this.soloTarget,
    this.quick = false,
  }) : random = random ?? Random(),
       optionSalt = optionSalt ?? Random().nextInt(1 << 30) {
    answeredCounts = List.generate(banks.length, (_) => List.filled(3, 0));
    scores = List.filled(banks.length, 0);
    correctAnswers = List.filled(banks.length, 0);
    wrongAnswers = List.filled(banks.length, 0);
    timedOutAnswers = List.filled(banks.length, 0);
    hardCorrect = List.filled(banks.length, 0);
    bestStreak = List.filled(banks.length, 0);
    streakFives = List.filled(banks.length, 0);
    steals = List.filled(banks.length, 0);
    _streak = List.filled(banks.length, 0);
    correctByCategory = List.generate(banks.length, (_) => <String, int>{});
    steps = List.filled(banks.length, 0);
    unlocked = List.filled(banks.length, false);
    cannonUsed = List.filled(banks.length, false);
    lootUsed = List.filled(banks.length, false);
    eliminateUsed = List.filled(banks.length, false);
    extendUsed = List.filled(banks.length, false);
    usedStones = List.generate(banks.length, (_) => <int>[]);
    stoneResults = List.generate(banks.length, (_) => <int, bool>{});
    surpriseStones = List.generate(
      banks.length,
      (_) => this.random.nextInt(stationCount) + 1,
    );
    surpriseClaimed = List.filled(banks.length, false);
    for (final bank in banks) {
      bank.sort((a, b) => a.number.compareTo(b.number));
    }
    _levels = banks
        .map(
          (bank) => Map<RaceQuestion, int>.fromEntries(
            bank.asMap().entries.map(
              (entry) => MapEntry(
                entry.value,
                entry.value.level?.clamp(1, 3) ??
                    min(3, entry.key * 3 ~/ max(1, bank.length) + 1),
              ),
            ),
          ),
        )
        .toList();
  }

  int levelOf(int lane, RaceQuestion question) {
    return _levels[lane][question]!;
  }

  List<RaceQuestion> available(int level) => availableFor(team, level);

  List<RaceQuestion> availableFor(int lane, int level) => banks[lane]
      .where(
        (q) =>
            levelOf(lane, q) == level &&
            !usedIds.contains('${q.id}:${q.normalizedText}') &&
            !usedTexts.contains(q.normalizedText),
      )
      .toList();

  /// Castle mode: stones of [level] already played by [lane].
  int stonesUsed(int lane, int level) =>
      usedStones[lane].where((stone) => levelOfStone(stone) == level).length;

  /// Medium opens after one easy, hard after three medium. Classic mode
  /// counts answers; castle mode counts played stones (timeouts included).
  /// A journey castle without easy stones opens medium at once.
  bool levelOpenFor(int lane, int level) =>
      level == 1 ||
      (level == 2 &&
          (castle ? stonesUsed(lane, 1) : answeredCounts[lane][0]) >=
              (quick || (stoneLevels != null && stonesOfLevel(1) == 0)
                  ? 0
                  : 1)) ||
      (level == 3 &&
          (castle ? stonesUsed(lane, 2) : answeredCounts[lane][1]) >=
              mediumToOpenHard);

  /// Castle mode: whether [lane] can still play [stone].
  bool stoneOpenFor(int lane, int stone) =>
      stoneInPlay(stone) &&
      !usedStones[lane].contains(stone) &&
      levelOpenFor(lane, levelOfStone(stone)) &&
      availableFor(lane, levelOfStone(stone)).isNotEmpty;

  bool get _stonesDone =>
      !List.generate(banks.length, _lanePlayable).any((open) => open);

  /// The hardest level with questions left for the player whose turn it is.
  int? get tiebreakLevel => _tiebreakLevel;
  int? get _tiebreakLevel => [
    3,
    2,
    1,
  ].where((level) => availableFor(team, level).isNotEmpty).firstOrNull;

  /// The pieces are all played, the score is tied (or a round is half
  /// done), and rounds remain: the next question is a tiebreak.
  bool get inTiebreak =>
      tiebreak &&
      castle &&
      banks.length == 2 &&
      _stonesDone &&
      (tiebreakAnswers.isOdd ||
          (scores[0] == scores[1] &&
              tiebreakAnswers < tiebreakRounds * 2 &&
              _tiebreakLevel != null));

  /// Round number shown to the players (1-based).
  int get tiebreakRound => tiebreakAnswers ~/ 2 + 1;

  /// Opens a tiebreak question for the player whose turn it is.
  bool chooseTiebreak({RaceQuestion? selectedQuestion}) {
    if (!inTiebreak || current != null || answered) return false;
    // The hardest level with questions left (the online rules check it too).
    final level = _tiebreakLevel;
    return level != null &&
        chooseLevel(level, selectedQuestion: selectedQuestion);
  }

  bool _lanePlayable(int lane) =>
      [for (var stone = 1; stone <= stationCount; stone++) stone]
          .any((stone) => stoneOpenFor(lane, stone));

  static int stoneLevel(int stone) => stone <= 3
      ? 1
      : stone <= 9
      ? 2
      : 3;
  bool levelUnlocked(int level) => levelOpenFor(team, level);
  int stoneForLevel(int level) {
    // Protocol 2 carries a platform number. Rotate within the chosen difficulty
    // without making the progress stones interactive or losing surprise bonuses.
    final first = level == 1
        ? 1
        : level == 2
        ? 4
        : 10;
    final count = level == 1
        ? 3
        : level == 2
        ? 6
        : 5;
    return first + answeredCounts[team][level - 1] % count;
  }

  bool canChooseStone(int stone) => castle
      ? stoneOpenFor(team, stone)
      : levelUnlocked(levelOfStone(stone)) &&
            available(levelOfStone(stone)).isNotEmpty;
  bool get hasPlayableQuestion => castle
      ? _lanePlayable(team) || (inTiebreak && _tiebreakLevel != null)
      : [
          1,
          2,
          3,
        ].any((level) => levelUnlocked(level) && available(level).isNotEmpty);
  bool get finished =>
      winner != null ||
      (castle &&
          (current == null || answered) &&
          !lootPending &&
          _stonesDone &&
          !inTiebreak) ||
      (!castle &&
          (current == null || answered) &&
          !banks.asMap().entries.any(
            (entry) => entry.value.any((q) {
              final level = levelOf(entry.key, q);
              final open =
                  level == 1 ||
                  (level == 2 && answeredCounts[entry.key][0] >= 1) ||
                  (level == 3 && answeredCounts[entry.key][1] >= 3);
              return open &&
                  !usedIds.contains('${q.id}:${q.normalizedText}') &&
                  !usedTexts.contains(q.normalizedText);
            }),
          ));
  int? get resultWinner {
    if (winner != null) return incomplete ? null : winner;
    if (!finished) return null;
    if (castle && banks.length == 1) {
      return scores[0] >= soloWin ? 0 : null;
    }
    final best = scores.reduce(max);
    return scores.where((score) => score == best).length == 1
        ? scores.indexOf(best)
        : null;
  }

  String? stoneLockReason(int stone) {
    final level = levelOfStone(stone);
    if (!levelUnlocked(level)) {
      if (level == 2) return 'جاوب على سؤال سهل لفتح الأحجار المتوسطة';
      final remaining =
          mediumToOpenHard -
          (castle ? stonesUsed(team, 2) : answeredCounts[team][1]);
      return 'جاوب على $remaining من الأسئلة المتوسطة لفتح الأحجار الصعبة';
    }
    if (available(level).isEmpty) return 'انتهت أسئلة هذا المستوى دون تكرار';
    return null;
  }

  bool chooseStone(int stone, {RaceQuestion? selectedQuestion}) {
    if (stone < 1 || stone > stationCount || !canChooseStone(stone)) {
      return false;
    }
    if (!chooseLevel(levelOfStone(stone), selectedQuestion: selectedQuestion)) {
      return false;
    }
    selectedStone = stone;
    if (castle) usedStones[team].add(stone);
    surpriseQuestion = !surpriseClaimed[team] && surpriseStones[team] == stone;
    return true;
  }

  List<RaceQuestion> selectionCandidates(int level) {
    var questions = available(level);
    if (questions.isEmpty) return questions;
    if (seenBefore.isNotEmpty) {
      final unseen = questions
          .where((q) => !_seenAge.containsKey(q.normalizedText))
          .toList();
      if (unseen.isNotEmpty) {
        questions = unseen;
      } else {
        // Everything was seen: keep the quarter seen longest ago.
        questions.sort(
          (a, b) => _seenAge[a.normalizedText]!.compareTo(
            _seenAge[b.normalizedText]!,
          ),
        );
        questions = questions.take(max(1, questions.length ~/ 4)).toList();
      }
    }
    // Optional sections join this pick only by chance.
    final optional = questions
        .where((q) => optionalCategories.contains(q.category))
        .toList();
    if (optional.isNotEmpty && optional.length < questions.length) {
      final joining = {
        for (final category in optionalCategories)
          if (random.nextInt(optionalOdds) == 0) category,
      };
      questions = questions
          .where(
            (q) =>
                !optionalCategories.contains(q.category) ||
                joining.contains(q.category),
          )
          .toList();
    }
    // Company-origin questions: not close together, and few in one match.
    final recentOrigin = originHistory
        .skip(max(0, originHistory.length - originGap))
        .any((origin) => origin);
    if (recentOrigin ||
        originHistory.where((o) => o).length >= originMostPerMatch) {
      final others = questions.where((q) => !q.isOrigin).toList();
      if (others.isNotEmpty) questions = others;
    }
    if (categoryHistory.isNotEmpty) {
      final alternatives = questions
          .where((q) => q.category != categoryHistory.last)
          .toList();
      if (alternatives.isNotEmpty) questions = alternatives;
    }
    final leastUsed = questions
        .map((q) => categoryCounts[q.category] ?? 0)
        .reduce(min);
    return questions
        .where((q) => (categoryCounts[q.category] ?? 0) == leastUsed)
        .toList();
  }

  bool chooseLevel(int level, {RaceQuestion? selectedQuestion}) {
    if (!levelUnlocked(level) ||
        level < 1 ||
        level > 3 ||
        current != null ||
        answered ||
        winner != null) {
      return false;
    }
    final questions = selectedQuestion == null
        ? selectionCandidates(level)
        : available(level);
    if (questions.isEmpty) return false;
    if (selectedQuestion != null && !questions.contains(selectedQuestion)) {
      return false;
    }
    chosenLevel = level;
    selectedStone = null;
    surpriseQuestion = false;
    current = selectedQuestion ?? questions[random.nextInt(questions.length)];
    categoryHistory.add(current!.category);
    originHistory.add(current!.isOrigin);
    categoryCounts.update(
      current!.category,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    usedIds.add('${current!.id}:${current!.normalizedText}');
    usedTexts.add(current!.normalizedText);
    onQuestionShown?.call(current!);
    return true;
  }

  /// Whether [armCannon] would work now.
  bool get canArmCannon =>
      !inTiebreak &&
      winner == null &&
      !answered &&
      current == null &&
      unlocked[team] &&
      !cannonUsed[team] &&
      !cannonArmed;

  bool armCannon() {
    if (inTiebreak ||
        winner != null ||
        answered ||
        current != null ||
        !unlocked[team] ||
        cannonUsed[team] ||
        cannonArmed) {
      return false;
    }
    cannonArmed = true;
    cannonUsed[team] = true;
    return true;
  }

  /// "حذف إجابة": once per match, from the start, on the player's own
  /// question (not during loot). Removes one wrong option.
  bool get canEliminate =>
      winner == null &&
      current != null &&
      !answered &&
      !lootPending &&
      eliminated == null &&
      !eliminateUsed[team];

  /// The wrong option to remove; deterministic so online devices agree.
  int? get eliminationChoice {
    if (!canEliminate) return null;
    final wrong = [
      for (var i = 0; i < current!.options.length; i++)
        if (i != current!.answer) i,
    ];
    return wrong[(optionSalt + current!.number) % wrong.length];
  }

  /// "وقت إضافي": once per match, on the player's own unanswered question;
  /// restarts the question timer at the full [questionSeconds].
  bool get canExtend =>
      winner == null &&
      current != null &&
      !answered &&
      !lootPending &&
      !extendUsed[team];

  /// Marks the helper used; the screen (or the online deadline) restarts the timer.
  bool extendTime() {
    if (!canExtend) return false;
    extendUsed[team] = true;
    return true;
  }

  bool eliminate(int option) {
    if (!canEliminate ||
        option < 0 ||
        option >= current!.options.length ||
        option == current!.answer) {
      return false;
    }
    eliminated = option;
    eliminateUsed[team] = true;
    return true;
  }

  void _countCorrect(int lane) {
    _streak[lane]++;
    bestStreak[lane] = max(bestStreak[lane], _streak[lane]);
    if (_streak[lane] % 5 == 0) streakFives[lane]++;
    if (chosenLevel == 3) hardCorrect[lane]++;
    correctByCategory[lane].update(
      current!.category,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }

  /// Whether [lane] used any helper this match (loot counts once attempted).
  bool usedAnyHelper(int lane) =>
      cannonUsed[lane] ||
      lootUsed[lane] ||
      eliminateUsed[lane] ||
      extendUsed[lane];

  void _award(int lane, int delta) {
    scores[lane] = max(0, scores[lane] + delta);
    steps[lane] = min(
      stationCount,
      scores[lane] * stationCount ~/ winningScore,
    );
    if (scores[lane] >= unlockScore) unlocked[lane] = true;
    if (!castle && scores[lane] >= winningScore) winner = lane;
  }

  bool submit(int option) {
    if (answered ||
        lootPending ||
        current == null ||
        winner != null ||
        option < 0 ||
        option >= current!.options.length) {
      return false;
    }
    // A piece's question is never a tiebreak, even when it starts tied.
    final tiebreakQuestion = inTiebreak && selectedStone == null;
    answeredCounts[team][chosenLevel! - 1]++;
    final correct = option == current!.answer;
    if (castle && selectedStone != null) {
      stoneResults[team][selectedStone!] = correct;
    }
    if (correct) {
      correctAnswers[team]++;
      _countCorrect(team);
    } else {
      wrongAnswers[team]++;
      _streak[team] = 0;
    }
    final value = questionPoints * (cannonArmed ? 2 : 1);
    if (correct) {
      final bonus = surpriseQuestion ? surpriseBonus : 0;
      if (surpriseQuestion) surpriseClaimed[team] = true;
      _award(team, value + bonus);
      feedback = 'إجابة صحيحة! +$value نقطة';
      if (bonus > 0) feedback += ' • حجر المفاجأة! +$bonus نقاط إضافية 🎁';
    } else {
      wrongOption = option;
      if (cannonArmed) _award(team, -questionPoints);
      feedback = cannonArmed
          ? 'أخطأت القذيفة! خسرت $questionPoints نقطة.'
          : 'إجابة خاطئة.';
      lootPending =
          (!tiebreakQuestion || lootInTiebreak) &&
          banks.length > 1 &&
          scores[opponent] >= 50 &&
          !lootUsed[opponent] &&
          // On one shared screen the opponent watched a wrong answer being
          // removed, so only the right one would be left to steal with.
          (lootAfterEliminate || eliminated == null);
    }
    if (tiebreakQuestion) tiebreakAnswers++;
    answered = !lootPending;
    cannonArmed = false;
    surpriseQuestion = false;
    return correct;
  }

  void timeOut() {
    if (answered || current == null) return;
    if (inTiebreak && selectedStone == null && !lootPending) tiebreakAnswers++;
    if (!lootPending) {
      timedOutAnswers[team]++;
      _streak[team] = 0;
      if (castle && selectedStone != null) {
        stoneResults[team][selectedStone!] = false;
      }
    }
    lootPending = false;
    answered = true;
    cannonArmed = false;
    surpriseQuestion = false;
    feedback = 'انتهى الوقت • 0 نقطة';
  }

  bool stealLoot(int option) {
    if (!lootPending ||
        winner != null ||
        current == null ||
        option == wrongOption ||
        option < 0 ||
        option >= current!.options.length) {
      return false;
    }
    lootUsed[opponent] = true;
    final correct = option == current!.answer;
    if (correct) {
      correctAnswers[opponent]++;
      steals[opponent]++;
      _countCorrect(opponent);
    } else {
      wrongAnswers[opponent]++;
      _streak[opponent] = 0;
    }
    if (correct) _award(opponent, questionPoints);
    feedback = correct
        ? 'نجحت سرقة الغنيمة! +$questionPoints نقطة للخصم.'
        : 'فشلت سرقة الغنيمة.';
    lootPending = false;
    answered = true;
    return correct;
  }

  void declineLoot() {
    if (!lootPending) return;
    lootPending = false;
    answered = true;
    feedback += ' تم تجاوز الغنيمة.';
  }

  void nextTurn() {
    if (!answered || lootPending || winner != null) return;
    team = (team + 1) % banks.length;
    previous = current;
    current = null;
    eliminated = null;
    chosenLevel = null;
    selectedStone = null;
    surpriseQuestion = false;
    wrongOption = null;
    answered = false;
    cannonArmed = false;
    feedback = '';
  }

  void skipExhaustedTurn() {
    if (current != null || winner != null || hasPlayableQuestion) {
      return;
    }
    answered = true;
    nextTurn();
  }
}

class CastleRaceScreen extends StatefulWidget {
  final List<String> names;
  final List<WarriorAge> ages;
  final QuestionRepository repository;
  final List<CastleCharacter>? characters;

  /// The side played by the profile owner: badges, photo and statistics go
  /// to this lane. Solo is always lane 0; null in a shared match counts nobody.
  final int? ownerLane;

  /// A journey stage (solo): its own piece levels, target and stars. The
  /// screen pops with 'next' when the player goes on to the next stage.
  final JourneyStage? stage;

  /// The question sections chosen in the paid version (null = all).
  final Set<String>? sections;
  const CastleRaceScreen({
    super.key,
    required this.names,
    required this.ages,
    this.repository = const QuestionRepository(),
    this.characters,
    this.ownerLane,
    this.stage,
    this.sections,
  });
  @override
  State<CastleRaceScreen> createState() => _CastleRaceScreenState();
}

class _CastleRaceScreenState extends State<CastleRaceScreen> {
  bool _allowExit = false, _confirmingExit = false;
  Future<void> _leave() async {
    if (_confirmingExit) return;
    _confirmingExit = true;
    final confirmed =
        match == null ||
        match!.finished ||
        await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('مغادرة المباراة؟'),
                content: const Text(
                  'لن تُحفظ نتيجة المباراة الحالية إذا غادرت.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('متابعة اللعب'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('مغادرة'),
                  ),
                ],
              ),
            ) ==
            true;
    if (!mounted) return;
    _confirmingExit = false;
    if (!confirmed) return;
    // A local match whose result is left by the back button: one ad too.
    if (widget.stage == null && match?.finished == true) {
      await GameAds.afterMatch();
      if (!mounted) return;
    }
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  RaceMatch? match;
  // Point helpers already announced, per match.
  final _announced = Expando<Set<String>>();
  bool offline = false;
  bool failed = false;
  int? selected;

  final _scroll = ScrollController();

  /// The match already counted toward the profile (once per match).
  RaceMatch? _recorded;

  bool _askingCannon = false;

  Future<void> _surrender(RaceMatch game) async {
    final lane = game.team;
    if (!await askSurrender(context) || !mounted || match != game) return;
    if (!game.surrender(lane)) return;
    setState(() {});
    await showSurrenderMessage(
      context,
      '${widget.names[lane]}: $surrenderComfort',
    );
  }

  Future<void> _chooseStone(int stone) async {
    final game = match;
    if (game == null || _askingCannon) return;
    if (game.canChooseStone(stone) && offersCannon(game)) {
      _askingCannon = true;
      final fire = await askCannon(context);
      _askingCannon = false;
      if (!mounted || match != game) return;
      if (fire) game.armCannon();
    }
    setState(() => game.chooseStone(stone));
  }

  int? get _ownerLane => widget.names.length == 1 ? 0 : widget.ownerLane;

  /// The owner's photo and badges for the map (other lanes show characters).
  List<PlayerLook?>? _looks;

  Future<void> _loadLook() async {
    final lane = _ownerLane;
    if (lane == null) return;
    final look = PlayerLook.of(await ProfileStore.load());
    if (!mounted) return;
    setState(
      () => _looks = List.generate(
        widget.names.length,
        (i) => i == lane ? look : null,
      ),
    );
  }

  /// Counts a finished match for the profile owner (once per match).
  Future<void> _recordFinished(RaceMatch game) async {
    if (_recorded == game) return;
    _recorded = game;
    if (widget.stage case final stage?) {
      await JourneyProgress.record(stage, stage.starsFor(game.scores[0]));
    }
    final lane = _ownerLane;
    if (lane == null) return;
    final awards = await ProfileStore.recordMatch(game, lane);
    await _loadLook();
    if (mounted) await showBadgeAwards(context, awards);
  }

  void _rematch() {
    final game = match;
    if (game == null) return;
    // The new castle is at the top of the page.
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      match = _newMatch(
        game.banks.map((bank) => List<RaceQuestion>.of(bank)).toList(),
      );
    });
  }

  QuestionHistory? _history;

  RaceMatch _newMatch(List<List<RaceQuestion>> banks) => RaceMatch(
    banks,
    castle: true,
    tiebreak: true,
    seenBefore: _history?.seen ?? const [],
    onQuestionShown: (q) => _history?.record(q.normalizedText),
    stoneLevels: widget.stage?.stoneLevels,
    soloTarget: widget.stage?.oneStar,
  );

  @override
  void initState() {
    super.initState();
    // A child in the match: fewer ads.
    GameAds.children = widget.ages.contains(WarriorAge.child);
    unawaited(GameAudio.music('castle'));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          CastleTutorial.showIfFirstTime(
            context,
            mode: widget.names.length == 1 ? 'solo' : 'local',
          ),
        );
      }
    });
    _load();
    _loadLook();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (match case final game?) GameAudio.react(game);
  }

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(GameAudio.music('menu'));
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      match = null;
      failed = false;
      selected = null;
    });
    try {
      final loaded = <WarriorAge, QuestionBank>{};
      for (final age in widget.ages.toSet()) {
        loaded[age] = await widget.repository.load(age);
      }
      _history ??= await QuestionHistory.load();
      if (!mounted) return;
      setState(() {
        offline = loaded.values.any((bank) => bank.offline);
        match = _newMatch(
          widget.ages
              .map(
                (age) => List<RaceQuestion>.of(
                  Sections.filter(loaded[age]!.questions, widget.sections),
                ),
              )
              .toList(),
        );
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  /// A player is picking a castle piece (not a question, result or tiebreak).
  bool get _over {
    final game = match;
    return game != null && game.finished && game.current == null;
  }

  /// Every piece is played and the score is tied: "سؤال الحسم" waits to start.
  bool get _tiebreakWaiting {
    final game = match;
    return game != null &&
        !game.finished &&
        game.current == null &&
        game.inTiebreak;
  }

  bool get _choosing {
    final game = match;
    return game != null &&
        !game.finished &&
        game.current == null &&
        !game.inTiebreak;
  }

  /// The castle across the whole screen while a player picks a piece: the
  /// board at full width at the bottom, the same castle blurred behind it
  /// and under the see-through app bar.
  ///
  /// With [overlay] (the tiebreak card) the castle only shows the result and
  /// the card sits on it.
  Widget _fullCastle(RaceMatch game, {Widget? overlay}) => Stack(
    fit: StackFit.expand,
    children: [
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            .26, .26, .26, 0, 4, //
            .26, .26, .26, 0, 4, //
            .26, .26, .26, 0, 4, //
            0, 0, 0, 1, 0,
          ]),
          child: Image.asset(
            CastleArt.black,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
      ),
      const ColoredBox(color: Color(0x590E1626)),
      // The castle's sky continues up to the top of the screen, so the
      // castle fills it with no empty band above.
      LayoutBuilder(
        builder: (context, box) {
          final width = min(box.maxWidth, 560.0);
          if (width / CastleArt.aspectRatio >= box.maxHeight) {
            return const SizedBox.shrink();
          }
          return Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: width,
              // Only the top of the sky stretches.
              child: const StretchBandImage(
                asset: CastleArt.black,
                imageSize: Size(941, 1671),
                bandTop: 0,
                bandBottom: 80,
                bandBlur: 16,
                colorFilter: ColorFilter.matrix([
                  .26, .26, .26, 0, 4, //
                  .26, .26, .26, 0, 4, //
                  .26, .26, .26, 0, 4, //
                  0, 0, 0, 1, 0,
                ]),
              ),
            ),
          );
        },
      ),
      LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          controller: _scroll,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  RaceArena(
                    rounded: false,
                    legend: false,
                    enabled: overlay == null,
                    // Whose turn it is, written in the castle's sky.
                    banner: overlay != null
                        ? null
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  // Solo: nobody else plays, so no "whose turn".
                                  game.banks.length == 1
                                      ? 'اضغط على قطعة من قلعتك'
                                      : 'دور ${widget.names[game.team]} • اضغط على قطعة من قلعتك',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: raceGold,
                                    fontFamily: 'Amiri',
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (game.cannonArmed)
                                const Text(
                                  '💣 ×2 القذيفة مفعّلة للسؤال القادم',
                                  style: TextStyle(fontSize: 14),
                                )
                              else if (helperReminder(game, game.team)
                                  case final reminder?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    reminder,
                                    key: const ValueKey('helper-reminder'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                    game: game,
                    names: widget.names,
                    characters: widget.characters,
                    ages: widget.ages,
                    looks: _looks,
                    onStone: _chooseStone,
                    center: overlay == null && game.canSurrender(game.team)
                        ? surrenderButton(() => _surrender(game))
                        : null,
                    onCannon: (lane) async {
                      // Between questions: an ad may come first.
                      if (!game.canArmCannon) return;
                      if (!mounted || !game.armCannon()) return;
                      setState(() {});
                      showHelperAnnouncement(
                        this.context,
                        player: widget.names[lane],
                        helper: 'القذيفة المضاعفة',
                        asset:
                            'assets/helpers/cannon_${lane == 0 ? 'blue' : 'red'}.png',
                      );
                    },
                  ),
                  if (!game.hasPlayableQuestion) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'لا توجد أسئلة متاحة في المستويات المفتوحة لهذا اللاعب.',
                      textAlign: TextAlign.center,
                    ),
                    FilledButton(
                      onPressed: () => setState(game.skipExhaustedTurn),
                      child: const Text('تجاوز الدور'),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('مباراة جديدة'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      if (overlay != null)
        SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: overlay,
              ),
            ),
          ),
        ),
    ],
  );

  Future<void> _afterQuestion(RaceMatch game) async {
    if (!mounted || game.finished || match != game) return;
    await announceUnlockedHelpers(
      context,
      game,
      widget.names,
      _announced[game] ??= {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = match;
    if (game?.current != null) {
      return QuestionScrollScreen(
        key: ValueKey(game!.current),
        game: game,
        names: widget.names,
        characters: widget.characters,
        // The question opens over this match's castle.
        background: ColoredBox(
          color: const Color(0xFF0E1626),
          child: Center(
            child: IgnorePointer(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: CastleBoard(
                  game: game,
                  names: widget.names,
                  characters: widget.characters,
                  looks: _looks,
                  enabled: false,
                  onStone: (_) {},
                ),
              ),
            ),
          ),
        ),
        onContinue: () {
          setState(() {
            if (game.finished) {
              game.current = null;
            } else {
              game.nextTurn();
            }
          });
          unawaited(_afterQuestion(game));
        },
      );
    }
    if (game != null && game.finished && _recorded != game) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _recordFinished(game),
      );
    }
    return PopScope(
      canPop: _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: floatingBar(
          leading: BackButton(onPressed: _leave),
          title: const Text('معركة القلعة'),
          actions: [
            IconButton(
              tooltip: 'كيف تلعب؟',
              onPressed: () => CastleTutorial.show(context),
              icon: const Icon(Icons.help_outline),
            ),
            const MusicToggleButton(),
            const SoundToggleButton(),
          ],
        ),
        body: game != null && _over
            // The celebration and the report, all on the castle.
            ? VictoryPanel(
                game: game,
                names: widget.names,
                characters: widget.characters,
                looks: _looks,
                // A journey stage goes on from its own card (no rematch).
                onRematch: widget.stage == null
                    ? () async {
                        await GameAds.afterMatch();
                        if (mounted) _rematch();
                      }
                    : null,
                onHome: () async {
                  // A local match: one ad when its result is left.
                  if (widget.stage == null) await GameAds.afterMatch();
                  if (!mounted) return;
                  Navigator.of(this.context).popUntil((route) => route.isFirst);
                },
                extra: switch (widget.stage) {
                  final stage? => StageResult(
                    stage: stage,
                    score: game.scores[0],
                    onNext: () => Navigator.pop(context, 'next'),
                    onMap: () => Navigator.pop(context),
                  ),
                  null => null,
                },
              )
            : game != null && _choosing
            ? _fullCastle(game)
            // "سؤال الحسم" on the castle itself: every piece is played.
            : game != null && _tiebreakWaiting
            ? _fullCastle(
                game,
                overlay: TiebreakCard(
                  game: game,
                  names: widget.names,
                  onStart: () => setState(game.chooseTiebreak),
                ),
              )
            : game == null
            ? Center(
                child: failed
                    ? FilledButton(
                        onPressed: _load,
                        child: const Text('تعذّر تحميل الأسئلة • حاول مجددًا'),
                      )
                    : const CircularProgressIndicator(),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(
                    controller: _scroll,
                    padding: EdgeInsets.only(
                      top: MediaQuery.paddingOf(context).top + 40,
                      bottom: 16,
                    ),
                    children: [
                      if (offline)
                        const Padding(
                          padding: EdgeInsets.all(8),
                          child: Text(
                            'تلعب بالنسخة المحفوظة من الأسئلة • الاتصال غير متاح',
                            textAlign: TextAlign.center,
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

class RaceArena extends StatelessWidget {
  final RaceMatch game;
  final List<String> names;
  final List<CastleCharacter>? characters;

  /// Each player's category, shown under the name (صغار / كبار).
  final List<WarriorAge>? ages;
  final bool enabled;
  final ValueChanged<int> onCannon;

  /// Optional photo and badges per lane (see [PlayerLook]).
  final List<PlayerLook?>? looks;

  /// A tapped castle piece (stone 1-14).
  final ValueChanged<int> onStone;

  /// Text in the castle's sky; see [CastleBoard.banner].
  final Widget? banner;

  /// On the stone path between the players (see CastleBoard.center).
  final Widget? center;
  final bool rounded;

  /// The "🟢 سهل 10 …" line under the castle.
  final bool legend;
  const RaceArena({
    this.banner,
    this.center,
    this.rounded = true,
    this.legend = true,
    required this.onStone,
    super.key,
    required this.game,
    required this.names,
    this.characters,
    this.ages,
    this.looks,
    this.enabled = true,
    required this.onCannon,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        children: [
          CastleBoard(
            game: game,
            names: names,
            characters: characters,
            ages: ages,
            looks: looks,
            enabled: enabled,
            onStone: onStone,
            banner: banner,
            center: center,
            rounded: rounded,
            fadeTop: !rounded,
            helpers: [
              for (var lane = 0; lane < names.length; lane++)
                PlayerHelpers(
                  compact: true,
                  key: ValueKey('player-helpers-$lane'),
                  name: '${names[lane]} • ${game.scores[lane]} نقطة',
                  blue: lane == 0,
                  unlocked: game.unlocked[lane],
                  lootUnlocked: game.scores[lane] >= 50,
                  cannonUsed: game.cannonUsed[lane],
                  lootUsed: game.lootUsed[lane],
                  armed: game.team == lane && game.cannonArmed,
                  lootAvailable: names.length > 1,
                  onCannon:
                      enabled &&
                          game.team == lane &&
                          game.unlocked[lane] &&
                          !game.cannonUsed[lane] &&
                          !game.cannonArmed
                      ? () => onCannon(lane)
                      : null,
                ),
            ],
          ),
          if (legend)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                '🟢 سهل 10 • 🟡 متوسط 20 • 🔴 صعب 30 • كل قطعة مرة واحدة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white70),
              ),
            ),
        ],
      ),
    ),
  );
}

class PlayerHelpers extends StatelessWidget {
  final String name;
  final bool blue,
      unlocked,
      lootUnlocked,
      cannonUsed,
      lootUsed,
      armed,
      lootAvailable;
  final VoidCallback? onCannon;

  /// Big icons without the name, for the grass of the castle board. Only the
  /// point helpers live here; "حذف إجابة" and "وقت إضافي" are on the question.
  final bool compact;
  const PlayerHelpers({
    super.key,
    this.compact = false,
    required this.name,
    required this.blue,
    required this.unlocked,
    required this.lootUnlocked,
    required this.cannonUsed,
    required this.lootUsed,
    required this.armed,
    required this.lootAvailable,
    required this.onCannon,
  });

  @override
  Widget build(BuildContext context) {
    final color = blue ? Colors.lightBlueAccent : Colors.redAccent;
    final suffix = blue ? 'blue' : 'red';
    // Point helpers appear only once earned (the loot needs an opponent).
    final tiles = [
      if (unlocked)
        _helper(
          context,
          'القذيفة المضاعفة',
          'cannon_$suffix',
          armed
              ? 'مفعّلة'
              : cannonUsed
              ? 'استُخدمت'
              : 'جاهزة',
          'ضعف نقاط الإجابة الصحيحة، وخسارة قيمة السؤال عند الخطأ. استخدام واحد في دورك.',
          color,
          !cannonUsed || armed,
          onCannon,
        ),
      if (lootAvailable && (lootUnlocked || lootUsed))
        _helper(
          context,
          'سرقة الغنيمة',
          'loot_$suffix',
          lootUsed ? 'استُخدمت' : 'جاهزة',
          'تتاح عند خطأ الخصم بعد جمع 50 نقطة. أجب عن سؤاله لكسب نقاطه. استخدام واحد.',
          color,
          !lootUsed,
          null,
        ),
    ];
    if (compact) {
      // Nothing earned yet: an invisible tile keeps the room, so both
      // players' cards stay level on the castle.
      if (tiles.isEmpty) {
        return Row(
          children: [
            Expanded(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0,
                  child: _helper(
                    context,
                    'القذيفة المضاعفة',
                    'cannon_$suffix',
                    'جاهزة',
                    '',
                    color,
                    false,
                    null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Expanded(child: SizedBox()),
          ],
        );
      }
      // One row of at most two big tiles (the cannon, then the loot).
      return Row(
        children: [
          for (final (i, tile) in tiles.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: tile),
          ],
          if (tiles.length == 1) ...[
            const SizedBox(width: 4),
            const Expanded(child: SizedBox()),
          ],
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xED10192E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            textAlign: TextAlign.center,
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, tile) in tiles.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(child: tile),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _helper(
    BuildContext context,
    String title,
    String asset,
    String status,
    String description,
    Color color,
    bool available,
    VoidCallback? action,
  ) => Semantics(
    label: '$name، $title، $status',
    button: true,
    child: Tooltip(
      message: '$title: $description',
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap:
            action ??
            () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text('$title • $status'),
                content: Text(description),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('حسنًا'),
                  ),
                ],
              ),
            ),
        child: Container(
          key: ValueKey('helper-$asset'),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xCC243044),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: available ? color : Colors.white24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: available ? 1 : .5,
                child: Image.asset(
                  'assets/helpers/$asset.png',
                  width: compact ? 66 : 44,
                  height: compact ? 66 : 44,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  // Placeholder until helper art exists for this asset.
                  errorBuilder: (_, error, trace) => Icon(
                    asset.startsWith('extra_time')
                        ? Icons.more_time
                        : Icons.content_cut,
                    size: 40,
                    color: color,
                  ),
                ),
              ),
              if (!compact)
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              Text(
                status,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: available ? color : Colors.white70,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Up to three small badges under a player, then "…" if there are more.
class BadgeStrip extends StatelessWidget {
  final List<String> badges;
  final double size;
  const BadgeStrip({super.key, required this.badges, this.size = 17});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 2),
    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
    decoration: BoxDecoration(
      color: const Color(0xCC10192E),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in badges.take(3))
          Image.asset(
            'assets/badges/$id.png',
            width: size,
            height: size,
            cacheWidth: 64,
            errorBuilder: (_, error, trace) => SizedBox(width: size),
          ),
        if (badges.length > 3)
          const Text('…', style: TextStyle(fontSize: 11, height: 1)),
      ],
    ),
  );
}

/// "سؤال الحسم": the score is tied after every piece, so each player answers
/// one question per round; whoever is ahead after a round wins the castle.
class TiebreakCard extends StatelessWidget {
  final RaceMatch game;
  final List<String> names;

  /// Null while it is the other player's turn (online).
  final VoidCallback? onStart;
  const TiebreakCard({
    super.key,
    required this.game,
    required this.names,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('tiebreak'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFF2A1B08),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: raceGold, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x99E9BD66), blurRadius: 18)],
    ),
    child: Column(
      children: [
        const Text(
          '⚡ سؤال الحسم ⚡',
          style: TextStyle(
            color: raceGold,
            fontSize: 30,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          game.tiebreakAnswers.isOdd
              ? 'دور ${names[game.team]} ليرد في الجولة نفسها!'
              : 'تعادل ${game.scores[0]} – ${game.scores[1]}! كل لاعب يجيب عن سؤال صعب، ومن يتقدّم بعد الجولة يربح القلعة.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        Text(
          'الجولة ${game.tiebreakRound} من ${RaceMatch.tiebreakRounds}',
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 12),
        if (onStart == null)
          Text(
            'بانتظار ${names[game.team]}…',
            style: const TextStyle(color: raceGold, fontSize: 18),
          )
        else
          FilledButton.icon(
            key: const ValueKey('tiebreak-start'),
            onPressed: onStart,
            style: FilledButton.styleFrom(
              backgroundColor: raceGold,
              foregroundColor: const Color(0xFF21170D),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              textStyle: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            icon: const Icon(Icons.bolt),
            label: Text('${names[game.team]}: إلى سؤال الحسم'),
          ),
      ],
    ),
  );
}
