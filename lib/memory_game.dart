import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'castle_character.dart';
import 'journey.dart';
import 'menu_audio.dart';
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

/// Pictures used for the pairs: characters only (owner's choice), the game
/// ones and the card-only ones in assets/characters/cards/.
const memoryCardFiles = [
  'young_scholar',
  'explorer',
  'spear_guard',
  'archer_boy',
];
List<String> get memoryFaces => [
  for (final character in CastleCharacter.values) character.asset,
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

  /// The result card shows a moment after the stage ends.
  bool _reveal = false;
  void _revealSoon() => Timer(const Duration(milliseconds: 1300), () {
    if (mounted) setState(() => _reveal = true);
  });
  int _mistakes = 0, _left = 0, _stars = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final random = widget.random ?? widget.stage.random;
    final faces = (memoryFaces..shuffle(random)).take(pairs).toList();
    _cards = [...faces, ...faces]..shuffle(random);
    _left = previewSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick(Timer _) {
    if (!mounted || _done) return;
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
    final columns = _cards.length <= 4
        ? 2
        : _cards.length <= 6
        ? 3
        : 4;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      appBar: AppBar(
        title: Text('🃏 المرحلة ${widget.stage.number}: ذاكرة الحارس'),
        centerTitle: true,
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_memory.jpg',
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(
                  _done
                      ? ''
                      : _preview
                      ? 'احفظ الكروت! تنقلب بعد $_left ثوانٍ 👀'
                      : 'طابق الأزواج • الوقت: $_left ثانية • الأخطاء: $_mistakes',
                  key: const ValueKey('memory-status'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    color: !_preview && _left <= 10
                        ? Colors.redAccent
                        : raceGold,
                    shadows: const [Shadow(blurRadius: 6)],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Center(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final rows = (_cards.length / columns).ceil();
                        final size = min(
                          (box.maxWidth - (columns - 1) * 8) / columns,
                          (box.maxHeight - (rows - 1) * 8) / rows,
                        );
                        final card = min(size, 120.0);
                        // Exactly [columns] cards a row (four make 2×2).
                        return SizedBox(
                          width: columns * card + (columns - 1) * 8,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (var i = 0; i < _cards.length; i++)
                                SizedBox(
                                  width: card,
                                  height: card,
                                  child: _card(i),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (_reveal)
                  StageResultCard(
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(int index) {
    final up = _preview || _matched.contains(index) || _open.contains(index);
    final matched = _matched.contains(index);
    return GestureDetector(
      key: ValueKey('memory-card-$index'),
      onTap: () => _tap(index),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: Container(
          key: ValueKey(up),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: up
                ? null
                : const LinearGradient(
                    colors: [Color(0xFF8A2A1E), Color(0xFF3D1410)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
            color: up ? const Color(0xFFFFF6DE) : null,
            border: Border.all(
              color: matched ? Colors.greenAccent : raceGold,
              width: matched ? 3 : 2,
            ),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
          ),
          padding: const EdgeInsets.all(6),
          child: up
              ? Image.asset(_cards[index], fit: BoxFit.contain)
              : const _CardBack(),
        ),
      ),
    );
  }
}

/// The back of a card: the castle in gold inside a thin gold frame.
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
