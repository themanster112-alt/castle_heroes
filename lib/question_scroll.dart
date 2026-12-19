import 'dart:async';

import 'stretch_image.dart';

import 'dart:ui' show ImageFilter;
import 'dart:math';

import 'package:flutter/material.dart';

import 'race_game.dart';
import 'motion.dart';
import 'menu_audio.dart';
import 'read_aloud.dart';
import 'castle_character.dart';
import 'helper_announcement.dart';
import 'helper_motion.dart';
import 'tutorial.dart' show HelpersTip;
import 'question_report.dart';

/// The question has its own view; its match stays owned by the selection view.
class QuestionScrollScreen extends StatefulWidget {
  final RaceMatch game;
  final List<String> names;
  final VoidCallback onContinue;
  final List<CastleCharacter>? characters;

  /// Shown behind the scroll (the castle of this match); a battle picture
  /// when absent.
  final Widget? background;
  const QuestionScrollScreen({
    super.key,
    required this.game,
    required this.names,
    required this.onContinue,
    this.characters,
    this.background,
  });

  @override
  State<QuestionScrollScreen> createState() => _QuestionScrollScreenState();
}

class _QuestionScrollScreenState extends State<QuestionScrollScreen>
    with SingleTickerProviderStateMixin {
  static const ink = Color(0xFF35200D);
  late final AnimationController _entrance;
  final ScrollController _scrollController = ScrollController();
  int? selected;
  int? _resultTeam;
  Timer? _timer, _returnTimer;
  int remaining = RaceMatch.questionSeconds;

  /// The answers show a moment after the question (see [AnswerPause]).
  bool _answersShown = AnswerPause.pause == Duration.zero;
  bool get _urgent => remaining <= 5 && !widget.game.answered;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    GameAudio.react(widget.game);
  }

  // Leave time to read the explanation, when the question has one.
  // Shorter (owner's choice): two seconds, three with an explanation.
  int get _resultSeconds => widget.game.current?.explanation == null ? 2 : 3;

  void _finish() {
    _timer?.cancel();
    _returnTimer?.cancel();
    _returnTimer = Timer(Duration(seconds: _resultSeconds), () {
      if (!mounted) return;
      widget.onContinue();
    });
  }

  Future<void> _answer(int option) async {
    if (widget.game.answered) return;
    final stealing = widget.game.lootPending;
    if (stealing) _timer?.cancel();
    var stolen = false;
    final cannon = !stealing && widget.game.cannonArmed;
    final shooter = widget.game.team;
    final before = widget.game.scores[shooter];
    setState(() {
      _resultTeam = widget.game.answeringTeam;
      selected = option;
      if (widget.game.lootPending) {
        stolen = widget.game.stealLoot(option);
      } else {
        widget.game.submit(option);
      }
    });
    if (cannon) {
      final change = widget.game.scores[shooter] - before;
      final name = widget.names[shooter];
      final hit = change > 0;
      final motion = showCannonResult(
        context,
        lane: shooter,
        hit: hit,
        points: change.abs(),
        message: hit
            ? 'أصاب $name بالقذيفة المضاعفة وربح ${change.abs()} نقطة! 💥'
            : 'طاشت قذيفة $name وخسر ${change.abs()} نقطة.',
      );
      // The loot offer waits for the cannon's card.
      if (widget.game.lootPending) await motion;
      if (!mounted) return;
    }
    if (stolen) {
      final stealer = widget.game.opponent;
      showLootStolen(
        context,
        lane: stealer,
        points: widget.game.questionPoints,
        message:
            'نجح ${widget.names[stealer]} بسرقة غنيمة ${widget.names[widget.game.team]} وأخذ نقاط السؤال!',
      );
    }
    if (widget.game.lootPending) {
      _timer?.cancel();
      final stealer = widget.game.opponent;
      // The loot is a choice: nothing is spent unless the stealer accepts.
      final accept = await showLootOffer(
        context,
        stealer: widget.names[stealer],
        missed: widget.names[widget.game.team],
        points: widget.game.questionPoints,
        asset: 'assets/helpers/loot_${stealer == 0 ? 'blue' : 'red'}.png',
      );
      if (!mounted) return;
      if (!accept) {
        setState(widget.game.declineLoot);
        _finish();
        return;
      }
      // Everyone sees who is stealing before the stealer answers.
      await showHelperAnnouncement(
        context,
        player: widget.names[stealer],
        helper: 'سرقة الغنيمة',
        asset: 'assets/helpers/loot_${stealer == 0 ? 'blue' : 'red'}.png',
      );
      if (!mounted) return;
      setState(() {
        selected = null;
        remaining = RaceMatch.questionSeconds;
      });
      _startTimer();
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    } else {
      _finish();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _returnTimer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        remaining--;
        if (remaining == 0) {
          if (widget.game.lootPending) {
            widget.game.declineLoot();
          } else {
            widget.game.timeOut();
          }
        }
      });
      if (remaining > 0 && remaining <= 10 && !widget.game.answered) {
        unawaited(
          GameAudio.effect(
            remaining <= 5 ? 'tick_urgent' : 'tick',
            volume: remaining <= 5 ? .5 : .3,
          ),
        );
      }
      if (remaining == 0) _finish();
    });
  }

  @override
  void initState() {
    super.initState();
    GameAudio.react(widget.game);
    unawaited(GameAudio.quiet(true));
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
    _entrance.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      if (widget.game.answered || (_timer?.isActive ?? false)) return;
      unawaited(_readThenStart());
    });
  }

  /// The question first, alone; then the answers, then the clock.
  Future<void> _readThenStart() async {
    if (!_answersShown) {
      await Future<void>.delayed(AnswerPause.pause);
      if (!mounted) return;
      setState(() => _answersShown = true);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
    }
    if (widget.game.answered || (_timer?.isActive ?? false)) return;
    await _startAfterTip();
  }

  /// The very first question explains its helpers before the clock starts.
  Future<void> _startAfterTip() async {
    await HelpersTip.showIfFirstTime(context, lane: widget.game.team);
    if (!mounted || widget.game.answered || (_timer?.isActive ?? false)) {
      return;
    }
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _returnTimer?.cancel();
    unawaited(GameAudio.quiet(false));
    unawaited(ReadAloud.stop());
    _entrance.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Stops the countdown while a helper's yes/no question is open.
  void _pauseForDialog(bool open) {
    if (open) {
      _timer?.cancel();
    } else if (mounted && !widget.game.answered && remaining > 0) {
      _startTimer();
    }
  }

  Widget _rollHeader(RaceMatch game, int displayTeam) => Row(
    key: const ValueKey('question-header'),
    mainAxisSize: MainAxisSize.min,
    children: [
      CharacterPortrait(
        character:
            widget.characters?[displayTeam] ??
            CastleCharacter.forLane(displayTeam),
        size: 52,
      ),
      const SizedBox(width: 8),
      Text(
        game.lootPending
            ? 'غنيمة المعركة • ${widget.names[game.opponent]}'
            : 'رسالة إلى ${widget.names[displayTeam]}',
        style: const TextStyle(fontSize: 24),
      ),
    ],
  );

  /// Both helpers stay visible on the bottom roll, used ones dimmed, so the
  /// player always remembers what is left.
  Widget _rollHelpers(RaceMatch game, double size) {
    final team = game.team;
    // Icons only (used ones dimmed): tapping one asks yes/no first, and the
    // timer waits for the answer.
    Widget item(Widget button, String label, bool used) => button;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        key: const ValueKey('question-helpers'),
        mainAxisSize: MainAxisSize.min,
        children: [
          item(
            QuestionHelperButton.eliminate(
              lane: team,
              size: size,
              onDialog: _pauseForDialog,
              onPressed: game.canEliminate
                  ? () =>
                        setState(() => game.eliminate(game.eliminationChoice!))
                  : null,
            ),
            'حذف إجابة',
            game.eliminateUsed[team],
          ),
          SizedBox(width: size * .8),
          item(
            QuestionHelperButton.extend(
              lane: team,
              size: size,
              onDialog: _pauseForDialog,
              onPressed: game.canExtend
                  ? () => setState(() {
                      if (game.extendTime()) {
                        remaining = RaceMatch.questionSeconds;
                      }
                    })
                  : null,
            ),
            'وقت إضافي',
            game.extendUsed[team],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final question = game.current!;
    final displayTeam = game.answered
        ? (_resultTeam ?? game.team)
        : game.answeringTeam;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.background case final background?)
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: background,
              )
            else
              Image.asset(
                'assets/question/battle.jpg',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            AnimatedContainer(
              key: const ValueKey('loot-background'),
              duration: const Duration(milliseconds: 400),
              color: game.lootPending
                  ? const Color(0xCC123D56)
                  : widget.background == null
                  ? const Color(0x20000000)
                  : const Color(0x66000000),
            ),
            SafeArea(
              child: AnimatedBuilder(
                animation: _entrance,
                builder: (context, child) {
                  final reducedMotion = MediaQuery.disableAnimationsOf(context);
                  final progress = reducedMotion
                      ? 1.0
                      : const Interval(
                          .375,
                          1,
                          curve: Curves.easeOutCubic,
                        ).transform(_entrance.value);
                  return IgnorePointer(
                    ignoring: !reducedMotion && !_entrance.isCompleted,
                    child: ExcludeSemantics(
                      excluding: progress == 0,
                      child: Opacity(
                        opacity: progress,
                        child: Transform.translate(
                          offset: Offset(0, -35 * (1 - progress)),
                          child: ClipRect(
                            clipper: _ScrollRevealClipper(progress),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: LayoutBuilder(
                  builder: (context, viewport) => SingleChildScrollView(
                    controller: _scrollController,
                    key: const ValueKey('question-scroll'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: LayoutBuilder(
                          builder: (context, paper) => Stack(
                            children: [
                              Positioned.fill(
                                // Only the paper between the rolls stretches, so a
                                // long question never pushes the rolls over the text.
                                child: const StretchBandImage(
                                  asset: 'assets/question/parchment.png',
                                  imageSize: Size(720, 1059),
                                  bandTop: 175,
                                  bandBottom: 875,
                                ),
                              ),
                              // The top roll carries who the message is for.
                              Positioned(
                                top: paper.maxWidth * .07,
                                height: paper.maxWidth * .14,
                                left: paper.maxWidth * .12,
                                right: paper.maxWidth * .12,
                                child: DefaultTextStyle(
                                  style: const TextStyle(
                                    fontFamily: 'Amiri',
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                    height: 1.2,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: _rollHeader(game, displayTeam),
                                  ),
                                ),
                              ),
                              // The bottom roll keeps the helpers in sight.
                              if (!game.answered && !game.lootPending)
                                Positioned(
                                  bottom: paper.maxWidth * .075,
                                  height: paper.maxWidth * .15,
                                  left: paper.maxWidth * .1,
                                  right: paper.maxWidth * .1,
                                  child: _rollHelpers(
                                    game,
                                    paper.maxWidth * .13,
                                  ),
                                ),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: max(580, viewport.maxHeight - 24),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    paper.maxWidth * .105,
                                    paper.maxWidth * .26,
                                    paper.maxWidth * .105,
                                    paper.maxWidth * .27,
                                  ),
                                  child: DefaultTextStyle(
                                    style: const TextStyle(
                                      fontFamily: 'Amiri',
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                      fontSize: 19,
                                      height: 1.5,
                                    ),
                                    textAlign: TextAlign.center,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (game.lootPending)
                                          Semantics(
                                            liveRegion: true,
                                            child: Container(
                                              key: const ValueKey(
                                                'loot-banner',
                                              ),
                                              margin: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF123D56),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: const Color(
                                                    0xFFEBC76A,
                                                  ),
                                                  width: 2,
                                                ),
                                              ),
                                              child: Column(
                                                children: [
                                                  Image.asset(
                                                    'assets/helpers/loot_${game.opponent == 0 ? 'blue' : 'red'}.png',
                                                    height: 64,
                                                    excludeFromSemantics: true,
                                                  ),
                                                  const Text(
                                                    'سرقة الغنيمة',
                                                    style: TextStyle(
                                                      color: Color(0xFFEBC76A),
                                                      fontSize: 26,
                                                    ),
                                                  ),
                                                  Text(
                                                    'دورك الآن يا ${widget.names[game.opponent]}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 23,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        Text(
                                          '${['سهل', 'متوسط', 'صعب'][game.chosenLevel! - 1]} • ${game.questionPoints} نقطة${game.cannonArmed ? ' • القذيفة مفعّلة ×2' : ''}',
                                          style: const TextStyle(fontSize: 16),
                                        ),
                                        Text(
                                          'الوقت المتبقي: $remaining ثانية',
                                          key: const ValueKey('answer-timer'),
                                          style: TextStyle(
                                            color: _urgent
                                                ? const Color(0xFFB3261E)
                                                : ink,
                                            fontSize: _urgent ? 24 : 19,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const Divider(
                                          color: Color(0x805F3915),
                                          height: 24,
                                        ),
                                        if (game.lootPending) ...[
                                          const Text(
                                            'أخطأ الخصم! أجب لتكسب الغنيمة، أو احتفظ بقدرتك.',
                                          ),
                                          TextButton(
                                            onPressed: () => setState(() {
                                              game.declineLoot();
                                              _finish();
                                            }),
                                            style: TextButton.styleFrom(
                                              foregroundColor: ink,
                                            ),
                                            child: const Text(
                                              'الاحتفاظ بسرقة الغنيمة',
                                            ),
                                          ),
                                        ],
                                        if (question.flagUrl != null)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            child: Image(
                                              image: question.flagAsset != null
                                                  ? AssetImage(
                                                      question.flagAsset!,
                                                    )
                                                  : NetworkImage(
                                                      question.flagUrl!,
                                                    ),
                                              height: question.imageHeight,
                                              semanticLabel: 'صورة السؤال',
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, error, trace) =>
                                                  const Text(
                                                    'تعذّر عرض صورة السؤال',
                                                  ),
                                            ),
                                          ),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                question.text,
                                                style: const TextStyle(
                                                  fontSize: 25,
                                                ),
                                              ),
                                            ),
                                            ReadAloudButton(
                                              text: () => ReadAloud.questionText(
                                                question.text,
                                                [
                                                  for (final i
                                                      in game
                                                          .currentOptionOrder)
                                                    if (i != game.eliminated ||
                                                        game.lootPending)
                                                      question.options[i],
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 22),
                                        AnswersGate(
                                          shown: _answersShown,
                                          children: [
                                            for (final i
                                                in game.currentOptionOrder)
                                              // A removed option returns for loot, so
                                              // the stealer still chooses between two;
                                              // after the answer it stays away (it was
                                              // a wrong one, and back it looked right).
                                              if (i != game.eliminated ||
                                                  game.lootPending ||
                                                  i == selected)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 12,
                                                      ),
                                                  child: AnswerReact(
                                                    result:
                                                        !game.answered &&
                                                            !(game.lootPending &&
                                                                i ==
                                                                    game.wrongOption)
                                                        ? 0
                                                        : i == question.answer
                                                        ? 1
                                                        : (i == selected ||
                                                              i ==
                                                                  game.wrongOption)
                                                        ? 2
                                                        : 0,
                                                    child: OutlinedButton(
                                                      onPressed:
                                                          game.answered ||
                                                              (game.lootPending &&
                                                                  i ==
                                                                      game.wrongOption)
                                                          ? null
                                                          : () => _answer(i),
                                                      style: OutlinedButton.styleFrom(
                                                        foregroundColor: ink,
                                                        disabledForegroundColor:
                                                            game.answered &&
                                                                (i ==
                                                                        question
                                                                            .answer ||
                                                                    i ==
                                                                        selected)
                                                            ? Colors.white
                                                            : ink.withValues(
                                                                alpha: .5,
                                                              ),
                                                        backgroundColor:
                                                            game.answered &&
                                                                i ==
                                                                    question
                                                                        .answer
                                                            ? const Color(
                                                                0xFF365A32,
                                                              )
                                                            : game.answered &&
                                                                  (i == selected ||
                                                                      i == game.wrongOption)
                                                            ? const Color(
                                                                0xFF893A29,
                                                              )
                                                            : game.lootPending &&
                                                                  i ==
                                                                      game.wrongOption
                                                            ? const Color(
                                                                0xFF893A29,
                                                              )
                                                            : const Color(
                                                                0x30FFF2CF,
                                                              ),
                                                        side: const BorderSide(
                                                          color: Color(
                                                            0xFF805321,
                                                          ),
                                                        ),
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 12,
                                                              vertical: 12,
                                                            ),
                                                        textStyle:
                                                            const TextStyle(
                                                              fontFamily:
                                                                  'Amiri',
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              fontSize: 20,
                                                            ),
                                                      ),
                                                      child: Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          if (game.answered &&
                                                              i ==
                                                                  question
                                                                      .answer)
                                                            const Icon(
                                                              Icons
                                                                  .check_circle,
                                                              color:
                                                                  Colors.white,
                                                              size: 20,
                                                            ),
                                                          if ((game.answered &&
                                                                  i !=
                                                                      question
                                                                          .answer &&
                                                                  (i ==
                                                                          selected ||
                                                                      i ==
                                                                          game.wrongOption)) ||
                                                              (game.lootPending &&
                                                                  i ==
                                                                      game.wrongOption))
                                                            const Icon(
                                                              Icons.cancel,
                                                              color:
                                                                  Colors.white,
                                                              size: 20,
                                                            ),
                                                          Flexible(
                                                            child: Text(
                                                              question
                                                                  .options[i],
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                          ],
                                        ),
                                        if (game.answered) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            game.feedback,
                                            semanticsLabel: game.feedback,
                                          ),
                                          if (question.explanation != null)
                                            QuestionExplanation(
                                              question.explanation!,
                                            ),
                                          ReportQuestionButton(
                                            question: question,
                                            color: parchmentInk,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            _resultSeconds == 2
                                                ? 'العودة إلى السباق خلال ثانيتين'
                                                : 'العودة إلى السباق خلال $_resultSeconds ثوانٍ',
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              top: 0,
              right: 8,
              child: SafeArea(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [MusicToggleButton(), SoundToggleButton()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A once-per-match helper used on the question itself.
/// Uses assets/helpers/{asset}_{blue,red}.png when present, else [icon].
class QuestionHelperButton extends StatelessWidget {
  final int lane;
  final VoidCallback? onPressed;
  final String label, asset, tooltip;
  final IconData icon;
  final double size;

  /// Told when the yes/no question opens (true) and closes (false), so a
  /// local game can stop its timer meanwhile.
  final void Function(bool open)? onDialog;
  const QuestionHelperButton.eliminate({
    super.key,
    required this.lane,
    required this.onPressed,
    this.size = 64,
    this.onDialog,
  }) : label = 'حذف إجابة',
       asset = 'eliminate',
       icon = Icons.content_cut,
       tooltip = 'يحذف إجابة خاطئة واحدة. مرة واحدة في المباراة.';
  const QuestionHelperButton.extend({
    super.key,
    required this.lane,
    required this.onPressed,
    this.size = 64,
    this.onDialog,
  }) : label = 'وقت إضافي',
       asset = 'extra_time',
       icon = Icons.more_time,
       tooltip = 'يعيد عدّاد السؤال إلى 20 ثانية. مرة واحدة في المباراة.';

  String get _question => asset == 'eliminate'
      ? 'هل ترغب بحذف إجابة خاطئة؟'
      : 'هل ترغب بإعادة الوقت إلى 20 ثانية؟';

  /// Asks before using the one-time helper.
  Future<void> _confirm(BuildContext context) async {
    onDialog?.call(true);
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => HelperConfirm(
        title: label,
        text:
            '$_question\nتستخدمها مرة واحدة فقط في المباراة.'
            '${onDialog == null ? '' : '\n⏸ وقت السؤال متوقف حتى تختار.'}',
      ),
    );
    if (yes == true) onPressed?.call();
    onDialog?.call(false);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '$label: $tooltip',
    child: Semantics(
      button: true,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed == null ? null : () => _confirm(context),
        child: Opacity(
          opacity: onPressed == null ? .5 : 1,
          child: Image.asset(
            'assets/helpers/${asset}_${lane == 0 ? 'blue' : 'red'}.png',
            width: size,
            height: size,
            excludeFromSemantics: true,
            errorBuilder: (_, error, trace) => CircleAvatar(
              radius: size * .44,
              child: Icon(icon, size: size * .47),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The yes/no question of a helper. It waits [seconds] only, so nobody uses
/// it to stop the clock: no choice counts as "no".
class HelperConfirm extends StatefulWidget {
  final String title, text;
  static const seconds = 5;
  const HelperConfirm({super.key, required this.title, required this.text});
  @override
  State<HelperConfirm> createState() => HelperConfirmState();
}

class HelperConfirmState extends State<HelperConfirm> {
  int _left = HelperConfirm.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left <= 1) {
        _timer?.cancel();
        Navigator.pop(context, false);
      } else {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('helper-confirm'),
    title: Text(widget.title),
    content: Text(widget.text),
    actions: [
      TextButton(
        key: const ValueKey('helper-confirm-no'),
        onPressed: () => Navigator.pop(context, false),
        child: Text('لا ($_left)'),
      ),
      FilledButton(
        key: const ValueKey('helper-confirm-yes'),
        style: FilledButton.styleFrom(minimumSize: const Size(80, 44)),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('نعم'),
      ),
    ],
  );
}

/// The "did you know" fact shown after a question is answered.
class QuestionExplanation extends StatelessWidget {
  final String text;
  const QuestionExplanation(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0x33E9BD66),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      '💡 $text',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 16),
    ),
  );
}

class _ScrollRevealClipper extends CustomClipper<Rect> {
  final double progress;
  const _ScrollRevealClipper(this.progress);
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * progress);
  @override
  bool shouldReclip(_ScrollRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

/// Ink colour of everything written on the parchment.
const parchmentInk = Color(0xFF35200D);

/// The question's paper with its two rolls, for screens that drive the
/// question themselves (online): [header] sits on the top roll, [footer]
/// (given the icon size that fits) on the bottom one, [children] between.
class QuestionParchment extends StatelessWidget {
  final Widget header;
  final Widget Function(double size)? footer;
  final List<Widget> children;
  final double minHeight;
  const QuestionParchment({
    super.key,
    required this.header,
    required this.children,
    this.footer,
    this.minHeight = 560,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, paper) => Stack(
      children: [
        const Positioned.fill(
          child: StretchBandImage(
            asset: 'assets/question/parchment.png',
            imageSize: Size(720, 1059),
            bandTop: 175,
            bandBottom: 875,
          ),
        ),
        Positioned(
          top: paper.maxWidth * .07,
          height: paper.maxWidth * .14,
          left: paper.maxWidth * .12,
          right: paper.maxWidth * .12,
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Amiri',
              fontWeight: FontWeight.w700,
              color: parchmentInk,
              height: 1.2,
            ),
            child: FittedBox(fit: BoxFit.scaleDown, child: header),
          ),
        ),
        if (footer case final footer?)
          Positioned(
            bottom: paper.maxWidth * .075,
            height: paper.maxWidth * .15,
            left: paper.maxWidth * .1,
            right: paper.maxWidth * .1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: footer(paper.maxWidth * .13),
            ),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              paper.maxWidth * .105,
              paper.maxWidth * .26,
              paper.maxWidth * .105,
              paper.maxWidth * .27,
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                color: parchmentInk,
                fontSize: 19,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// An answer button written on the parchment. [state]: 1 the right answer
/// revealed, -1 a wrong pick, 0 plain.
ButtonStyle parchmentOptionStyle(int state) => OutlinedButton.styleFrom(
  foregroundColor: parchmentInk,
  disabledForegroundColor: state == 0
      ? parchmentInk.withValues(alpha: .5)
      : Colors.white,
  backgroundColor: state > 0
      ? const Color(0xFF365A32)
      : state < 0
      ? const Color(0xFF893A29)
      : const Color(0x30FFF2CF),
  side: const BorderSide(color: Color(0xFF805321)),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  textStyle: const TextStyle(
    fontFamily: 'Amiri',
    fontWeight: FontWeight.w700,
    fontSize: 20,
  ),
);
