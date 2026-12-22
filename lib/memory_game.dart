import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart' show WarriorAge, raceGold;

/// "ذاكرة الحارس": the cards show for a few seconds, turn over, and the
/// player matches the pairs before the time runs out. Each cycle of the
/// journey has more cards and less time.
class MemoryGameScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass a fixed order.
  final Random? random;
  const MemoryGameScreen({super.key, required this.stage, this.random});

  @override
  State<MemoryGameScreen> createState() => _MemoryGameScreenState();
}

/// Pictures used for the pairs: the castle folk of assets/characters/cards/
/// (owner's choice: not the heroes players pick).
const memoryCardFiles = [
  'sage',
  'merchant',
  'blacksmith',
  'astronomer',
  'guard_captain',
  'swordswoman',
  'young_scholar',
  'explorer',
  'spear_guard',
  'archer_boy',
];
List<String> get memoryFaces => [
  for (final file in memoryCardFiles) 'assets/characters/cards/$file.png',
];

class _MemoryGameScreenState extends State<MemoryGameScreen> {
  /// 4 cards in the first castle, two more in each next one, up to 12 for
  /// children and 16 for adults.
  late final int cards = min(
    4 + 2 * widget.stage.cycle,
    widget.stage.age == WarriorAge.child ? 12 : 16,
  );
  late final int pairs = cards ~/ 2;
  late final int previewSeconds = 2 + (pairs + 1) ~/ 2;
  late final int limitSeconds = 20 + pairs * 6;

  late final List<String> _cards;

  /// The faces in board order (tests).
  @visibleForTesting
  List<String> get cardsForTest => _cards;
  final Set<int> _matched = {};
  final List<int> _open = [];
  bool _preview = true, _busy = false, _done = false;

  /// The one peek of a stage: all the cards face up for two seconds.
  bool _peeked = false, _peekUp = false;

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 1300), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _mistakes = 0, _left = 0, _stars = 0;
  Timer? _timer;
  bool _paused = false;

  /// The explanation of the game; the clock waits while it is open.
  Future<void> _help({bool force = false}) async {
    _paused = true;
    await GameIntro.show(context, StageKind.memory, force: force);
    _paused = false;
  }

  @override
  void initState() {
    super.initState();
    final random = widget.random ?? widget.stage.random;
    final faces = (memoryFaces..shuffle(random)).take(pairs).toList();
    _cards = [...faces, ...faces]..shuffle(random);
    _left = previewSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_help());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// "ألقِ نظرة": every card face up for two seconds, once in a stage. It
  /// counts as one mistake, unless an ad is watched for it (or the paid
  /// version is owned).
  Future<void> _peek() async {
    bool blocked() => _preview || _busy || _done || _peeked || _open.isNotEmpty;
    if (blocked()) return;
    _paused = true;
    final free = await HelperChoice.ask(context, 'يُحسب عليك خطأ واحد');
    _paused = false;
    if (free == null || !mounted || blocked()) return;
    unawaited(GameAudio.effect('reveal'));
    setState(() {
      _peeked = true;
      _peekUp = true;
      _busy = true;
      _paused = true;
      if (!free) _mistakes += 1;
    });
    Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _peekUp = false;
        _busy = false;
        _paused = false;
      });
    });
  }

  void _tick(Timer _) {
    if (!mounted || _done || _paused) return;
    setState(() {
      _left--;
      if (_left > 0) return;
      if (_preview) {
        _preview = false;
        _left = limitSeconds;
      } else {
        _finish();
      }
    });
  }

  void _tap(int index) {
    if (_preview || _busy || _done) return;
    if (_matched.contains(index) || _open.contains(index)) return;
    setState(() => _open.add(index));
    unawaited(GameAudio.effect('card_flip'));
    if (_open.length < 2) return;
    final [a, b] = _open;
    if (_cards[a] == _cards[b]) {
      unawaited(GameAudio.effect('match'));
      setState(() {
        _matched.addAll([a, b]);
        _open.clear();
        if (_matched.length == _cards.length) _finish();
      });
      return;
    }
    _busy = true;
    _mistakes++;
    Timer(const Duration(milliseconds: 750), () {
      if (!mounted) return;
      setState(() {
        _open.clear();
        _busy = false;
      });
    });
  }

  /// Every pair found: 3 stars with few mistakes; time out gives none.
  void _finish() {
    _done = true;
    _revealSoon();
    _timer?.cancel();
    final complete = _matched.length == _cards.length;
    _stars = !complete
        ? 0
        : _mistakes <= pairs ~/ 2
        ? 3
        : _mistakes <= pairs
        ? 2
        : 1;
    unawaited(JourneyProgress.record(widget.stage, _stars));
  }

  void _retry() => Navigator.pop(context, 'retry');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2A1A0E),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('🃏 المرحلة ${widget.stage.number}: ذاكرة الحارس'),
        actions: [
          IconButton(
            key: const ValueKey('memory-peek'),
            tooltip: 'ألقِ نظرة على الكروت',
            onPressed: _peeked || _preview || _done ? null : _peek,
            icon: const Icon(Icons.visibility_outlined),
          ),
          IconButton(
            key: const ValueKey('memory-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () => _help(force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          // The table picture covers the screen; the cards lie on the clear
          // middle of its top (fractions of the picture, away from the
          // candles and scrolls in the corners).
          final scale = max(
            box.maxWidth / _tableSize.width,
            box.maxHeight / _tableSize.height,
          );
          final shown = _tableSize * scale;
          final origin = Offset(
            (box.maxWidth - shown.width) / 2,
            (box.maxHeight - shown.height) / 2,
          );
          final top = MediaQuery.paddingOf(context).top + kToolbarHeight + 34;
          final area = Rect.fromLTRB(
            max(6, origin.dx + shown.width * .05),
            max(top, origin.dy + shown.height * .15),
            min(box.maxWidth - 6, origin.dx + shown.width * .95),
            min(box.maxHeight - 8, origin.dy + shown.height * .85),
          );
          const gap = 8.0;
          // Cards stand tall like playing cards (2:3); the rows and columns
          // that give the biggest cards win.
          double widthFor(int columns) {
            final rows = (_cards.length / columns).ceil();
            return min(
              (area.width - (columns - 1) * gap) / columns,
              (area.height - (rows - 1) * gap) / rows / 1.5,
            );
          }

          var columns = 2;
          for (var c = 3; c <= 4; c++) {
            if (widthFor(c) > widthFor(columns) + 1) columns = c;
          }
          final card = min(widthFor(columns), 190.0);
          return Stack(
            children: [
              Positioned(
                left: origin.dx,
                top: origin.dy,
                width: shown.width,
                height: shown.height,
                child: Image.asset(
                  'assets/backgrounds/memory_table.jpg',
                  fit: BoxFit.fill,
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: top - 30,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xAA120C06),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
                      child: Text(
                        _done
                            ? ''
                            : _preview
                            ? 'احفظ الكروت! تنقلب بعد $_left ثوانٍ 👀'
                            : 'طابق الأزواج • الوقت: $_left ثانية • الأخطاء: $_mistakes',
                        key: const ValueKey('memory-status'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          color: !_preview && _left <= 10
                              ? Colors.redAccent
                              : raceGold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: area,
                child: Center(
                  // Exactly [columns] cards a row (four make 2×2).
                  child: SizedBox(
                    width: columns * card + (columns - 1) * gap,
                    child: Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < _cards.length; i++)
                          SizedBox(
                            width: card,
                            height: card * 1.5,
                            child: _card(i),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_reveal)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: StageResultCard(
                        stage: widget.stage,
                        stars: _stars,
                        hint: _stars == 0
                            ? 'انتهى الوقت قبل أن تطابق كل الكروت. حاول مجددًا!'
                            : _stars < 3
                            ? 'طابقتها كلها بـ $_mistakes أخطاء. أخطاء أقل تعطيك نجومًا أكثر.'
                            : 'ذاكرة حارس حقيقي! 🏆',
                        onNext: () => Navigator.pop(context, 'next'),
                        onMap: () => Navigator.pop(context),
                        onRetry: _retry,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(int index) {
    final up =
        _preview ||
        _peekUp ||
        _matched.contains(index) ||
        _open.contains(index);
    final matched = _matched.contains(index);
    Widget face(bool front) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: front
            ? null
            : const LinearGradient(
                colors: [Color(0xFF8A2A1E), Color(0xFF3D1410)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
        color: front ? const Color(0xFFFFF6DE) : null,
        border: Border.all(
          color: matched ? Colors.greenAccent : raceGold,
          width: matched ? 3 : 2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 8,
            offset: Offset(2, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: front
          ? Image.asset(_cards[index], fit: BoxFit.contain)
          : const _CardBack(),
    );
    final still = reduceMotion(context);
    return GestureDetector(
      key: ValueKey('memory-card-$index'),
      onTap: () => _tap(index),
      // The card turns over like a real one; a found pair hops.
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: matched ? 1 : 0),
        duration: Duration(milliseconds: still ? 0 : 450),
        builder: (context, hop, child) => Transform.translate(
          offset: Offset(0, -sin(hop * pi) * 12),
          child: Transform.scale(scale: 1 + sin(hop * pi) * .08, child: child),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: up ? 1 : 0),
          duration: Duration(milliseconds: still ? 0 : 320),
          curve: Curves.easeInOut,
          builder: (context, turn, _) {
            final front = turn >= .5;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0015)
                ..rotateY((front ? 1 - turn : -turn) * pi),
              child: face(front),
            );
          },
        ),
      ),
    );
  }
}

/// The back of a card: the castle in gold inside a thin gold frame.
/// The table picture (1086 x 1448).
const _tableSize = Size(1086, 1448);

class _CardBack extends StatelessWidget {
  const _CardBack();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: const Color(0x99E9BD66)),
      gradient: const RadialGradient(
        colors: [Color(0xFFA8392A), Color(0xFF5A1C14)],
        radius: .8,
      ),
    ),
    child: LayoutBuilder(
      builder: (context, box) => Center(
        child: Icon(
          Icons.castle,
          size: box.maxWidth * .55,
          color: raceGold,
          shadows: const [Shadow(blurRadius: 4)],
        ),
      ),
    ),
  );
}
