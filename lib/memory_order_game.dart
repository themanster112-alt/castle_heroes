import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'game_intro.dart';
import 'helper_choice.dart';
import 'journey.dart';
import 'memory_game.dart' show memoryFaces;
import 'menu_audio.dart';
import 'motion.dart';
import 'race_game.dart' show WarriorAge, raceGold;

/// "ذاكرة الحارس" the other way: a few cards show in a row, then they go
/// down on the table among other cards, and the player puts them back in the
/// order they came. Each cycle of the journey has more cards to remember.
class MemoryOrderScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass a fixed order.
  final Random? random;
  const MemoryOrderScreen({super.key, required this.stage, this.random});

  @override
  State<MemoryOrderScreen> createState() => _MemoryOrderScreenState();
}

class _MemoryOrderScreenState extends State<MemoryOrderScreen> {
  /// 3 cards to remember in the first castle, one more in each next one, up
  /// to 5 for children and 6 for adults.
  late final int count = min(
    3 + widget.stage.cycle,
    widget.stage.age == WarriorAge.child ? 5 : 6,
  );
  late final int previewSeconds = 2 + count;
  late final int limitSeconds = 25 + count * 8;

  /// The cards in the order they were shown.
  late final List<String> _target;

  /// Everything on the table (the cards to remember and others), mixed.
  late final List<String> _pool;

  /// The row the player fills; a card put right stays where it is.
  late final List<String?> _slots = List.filled(count, null);
  final Set<int> _locked = {};

  @visibleForTesting
  List<String> get targetForTest => _target;
  @visibleForTesting
  List<String> get poolForTest => _pool;
  @visibleForTesting
  int get mistakesForTest => _mistakes;

  bool _preview = true, _busy = false, _done = false, _reveal = false;
  bool _peeked = false, _peekUp = false, _paused = false;
  int _mistakes = 0, _left = 0, _stars = 0;
  Timer? _timer;

  Future<void> _help({bool force = false}) async {
    _paused = true;
    await GameIntro.show(context, StageKind.memoryOrder, force: force);
    _paused = false;
  }

  @override
  void initState() {
    super.initState();
    final random = widget.random ?? widget.stage.random;
    final faces = (memoryFaces..shuffle(random));
    _target = faces.take(count).toList();
    // The table holds twice as many cards as are to be remembered (the ten
    // pictures are all there are).
    _pool = (faces.take(min(faces.length, count * 2)).toList()
      ..shuffle(random));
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

  /// One look at the row again for two seconds, once in a stage. It counts as
  /// one mistake, unless an ad is watched for it (or the paid version).
  Future<void> _peek() async {
    bool blocked() => _preview || _busy || _done || _peeked;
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

  /// A card of the table goes to the first empty place of the row.
  void _takeFromTable(int index) {
    if (_preview || _busy || _done || _peekUp) return;
    final face = _pool[index];
    if (_slots.contains(face)) return;
    final at = _slots.indexOf(null);
    if (at < 0) return;
    unawaited(GameAudio.effect('card_flip'));
    setState(() => _slots[at] = face);
    if (!_slots.contains(null)) _judge();
  }

  /// A card of the row goes back to the table (unless it was put right).
  void _giveBack(int slot) {
    if (_preview || _busy || _done || _peekUp) return;
    if (_locked.contains(slot) || _slots[slot] == null) return;
    setState(() => _slots[slot] = null);
  }

  /// The row is full: right cards stay, wrong ones go back (a mistake each).
  void _judge() {
    final wrong = [
      for (var i = 0; i < count; i++)
        if (_slots[i] != _target[i]) i,
    ];
    for (var i = 0; i < count; i++) {
      if (_slots[i] == _target[i]) _locked.add(i);
    }
    if (wrong.isEmpty) {
      unawaited(GameAudio.effect('match'));
      _finish();
      return;
    }
    unawaited(GameAudio.effect('wrong', volume: .5));
    _busy = true;
    _mistakes += wrong.length;
    Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        for (final i in wrong) {
          _slots[i] = null;
        }
        _busy = false;
      });
    });
  }

  /// Every card in place: 3 stars with few mistakes; time out gives none.
  void _finish() {
    _done = true;
    _timer?.cancel();
    final complete = !_slots.contains(null) && _locked.length == count;
    _stars = !complete
        ? 0
        : _mistakes <= count ~/ 2
        ? 3
        : _mistakes <= count
        ? 2
        : 1;
    unawaited(JourneyProgress.record(widget.stage, _stars));
    Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _reveal = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2A1A0E),
      extendBodyBehindAppBar: true,
      appBar: floatingBar(
        title: Text('🃏 المرحلة ${widget.stage.number}: ذاكرة الترتيب'),
        actions: [
          IconButton(
            key: const ValueKey('order-help'),
            tooltip: 'كيف ألعب؟',
            onPressed: () => _help(force: true),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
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
          // The row is as wide as the table allows; the cards of the table
          // sit in rows of five.
          // Five or six cards stand in two lines (3 + 3) so they stay big.
          final perLine = count > 4 ? 3 : count;
          final lines = (count / perLine).ceil();
          final fit = lines > 1
              ? (area.height - 2 * gap) / 6.5
              : area.height / 6;
          final rowCard = min(
            (area.width - (perLine - 1) * gap) / perLine,
            min(110.0, fit),
          );
          final tableColumns = min(5, _pool.length);
          final tableCard = min(
            (area.width - (tableColumns - 1) * gap) / tableColumns,
            min(96.0, lines > 1 ? fit : area.height / 6),
          );
          // Where a place of the row, and a card of the table, stand.
          final rowsH = lines * rowCard * 1.5 + (lines - 1) * gap;
          final poolRows = (_pool.length / tableColumns).ceil();
          final poolH = poolRows * tableCard * 1.5 + (poolRows - 1) * gap;
          final spacer = rowCard * .5;
          final top0 =
              area.top + max(0.0, (area.height - rowsH - spacer - poolH) / 2);
          Offset slotAt(int k) {
            final line = k ~/ perLine;
            final n = min(perLine, count - line * perLine);
            final w = n * rowCard + (n - 1) * gap;
            return Offset(
              area.left +
                  (area.width - w) / 2 +
                  // Arabic: the first place is on the right.
                  (n - 1 - k % perLine) * (rowCard + gap),
              top0 + line * (rowCard * 1.5 + gap),
            );
          }

          Offset poolAt(int j) {
            final row = j ~/ tableColumns;
            final n = min(tableColumns, _pool.length - row * tableColumns);
            final w = n * tableCard + (n - 1) * gap;
            return Offset(
              area.left +
                  (area.width - w) / 2 +
                  (j % tableColumns) * (tableCard + gap),
              top0 + rowsH + spacer + row * (tableCard * 1.5 + gap),
            );
          }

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
                            ? 'احفظ الترتيب! يختفي بعد $_left ثوانٍ 👀'
                            : 'أعد الترتيب • الوقت: $_left ثانية • الأخطاء: $_mistakes',
                        key: const ValueKey('order-status'),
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
              // The places of the row (the cards stand on them while shown).
              for (var i = 0; i < count; i++)
                AnimatedPositioned(
                  key: ValueKey('order-place-$i'),
                  duration: Duration.zero,
                  left: slotAt(i).dx,
                  top: slotAt(i).dy,
                  width: rowCard,
                  height: rowCard * 1.5,
                  child: _peekUp ? _face(_target[i], locked: false) : _slot(i),
                ),
              // The cards of the table. At first those to remember stand in
              // the row, in their order; when they are hidden they glide to
              // their (shuffled) places on the table.
              for (var j = 0; j < _pool.length; j++)
                AnimatedPositioned(
                  key: ValueKey('order-card-${_pool[j]}'),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeInOutCubic,
                  left:
                      (_preview && _target.contains(_pool[j])
                              ? slotAt(_target.indexOf(_pool[j]))
                              : poolAt(j))
                          .dx,
                  top:
                      (_preview && _target.contains(_pool[j])
                              ? slotAt(_target.indexOf(_pool[j]))
                              : poolAt(j))
                          .dy,
                  width: _preview && _target.contains(_pool[j])
                      ? rowCard
                      : tableCard,
                  height:
                      (_preview && _target.contains(_pool[j])
                          ? rowCard
                          : tableCard) *
                      1.5,
                  child: IgnorePointer(
                    ignoring: _preview || _peekUp,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 500),
                      opacity: _preview && !_target.contains(_pool[j])
                          ? 0
                          : _slots.contains(_pool[j])
                          ? .25
                          : 1,
                      child: GestureDetector(
                        key: ValueKey('order-pool-$j'),
                        onTap: () => _takeFromTable(j),
                        child: _face(_pool[j], locked: false),
                      ),
                    ),
                  ),
                ),
              if (!_reveal)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Center(
                        child: OutlinedButton.icon(
                          key: const ValueKey('order-peek'),
                          onPressed: _peeked || _preview || _done
                              ? null
                              : _peek,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: raceGold,
                            side: const BorderSide(color: raceGold),
                            backgroundColor: const Color(0x9910192E),
                          ),
                          icon: const Text('👁'),
                          label: const Text('نظرة (−خطأ)'),
                        ),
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
                            ? 'انتهى الوقت قبل أن ترتّب الكروت. حاول مجددًا!'
                            : _stars < 3
                            ? 'رتّبتها بـ $_mistakes أخطاء. أخطاء أقل تعطيك نجومًا أكثر.'
                            : 'ذاكرة حارس حقيقي! 🏆',
                        onNext: () => Navigator.pop(context, 'next'),
                        onMap: () => Navigator.pop(context),
                        onRetry: () => Navigator.pop(context, 'retry'),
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

  /// A place of the row: empty, filled, or filled and right.
  Widget _slot(int i) {
    final face = _slots[i];
    return GestureDetector(
      key: ValueKey('order-slot-$i'),
      onTap: () => _giveBack(i),
      child: face == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: const Color(0x66000000),
                border: Border.all(color: const Color(0x99E9BD66), width: 2),
              ),
              child: Center(
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    color: raceGold,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            )
          : _face(
              face,
              locked: _locked.contains(i),
              wrong: _busy && face != _target[i],
            ),
    );
  }

  Widget _face(String asset, {required bool locked, bool wrong = false}) =>
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFFFFF6DE),
          border: Border.all(
            color: locked
                ? Colors.greenAccent
                : wrong
                ? Colors.redAccent
                : raceGold,
            width: locked || wrong ? 3 : 2,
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
        child: Image.asset(asset, fit: BoxFit.contain),
      );
}

/// The table picture (1086 x 1448).
const _tableSize = Size(1086, 1448);
