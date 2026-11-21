import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'journey.dart';
import 'race_game.dart';

/// One ordering set: four cards in their right order (the data's order).
class OrderingSet {
  final String id, prompt, age;
  final int level;
  final List<(String, String?)> items;
  const OrderingSet(this.id, this.prompt, this.age, this.level, this.items);

  factory OrderingSet.fromJson(Map<String, dynamic> json) => OrderingSet(
    json['id'] as String,
    json['prompt'] as String,
    json['age'] as String,
    json['level'] as int,
    [
      for (final item in json['items'] as List)
        (item['text'] as String, item['note'] as String?),
    ],
  );

  bool fits(WarriorAge age) =>
      this.age == 'all' ||
      this.age == (age == WarriorAge.child ? 'child' : 'adult');
}

/// Sets for a stage: the player's age, harder ones in later castles, and a
/// different slice each castle.
List<T> pickForStage<T>(
  List<T> all,
  JourneyStage stage,
  int count,
  int Function(T) level,
) {
  final maxLevel = switch (stage.cycle) {
    0 => 1,
    1 => 2,
    _ => 3,
  };
  var pool = all.where((item) => level(item) <= maxLevel).toList();
  if (pool.length < count) pool = List.of(all);
  final start = (stage.cycle * count) % max(1, pool.length).toInt();
  return [
    for (var i = 0; i < min<int>(count, pool.length); i++)
      pool[(start + i) % pool.length],
  ];
}

/// "ترتيب الأحداث": three sets of four cards to drag into order.
class OrderingScreen extends StatefulWidget {
  final JourneyStage stage;

  /// Tests pass their own sets.
  final List<OrderingSet>? sets;
  const OrderingScreen({super.key, required this.stage, this.sets});

  @override
  State<OrderingScreen> createState() => _OrderingScreenState();
}

class _OrderingScreenState extends State<OrderingScreen> {
  static const count = 3;
  final _random = Random();
  List<OrderingSet>? _sets;
  int _index = 0, _solved = 0;
  late List<int> _order;
  bool? _right;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var all = widget.sets;
    if (all == null) {
      final data = jsonDecode(
        await rootBundle.loadString('data/journey/ordering.json'),
      ) as List;
      all = [
        for (final item in data)
          OrderingSet.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    }
    final mine = all.where((set) => set.fits(widget.stage.age)).toList();
    if (!mounted) return;
    setState(
      () => _sets = pickForStage(mine, widget.stage, count, (s) => s.level),
    );
    _shuffle();
  }

  void _shuffle() {
    final n = _sets![_index].items.length;
    do {
      _order = List.generate(n, (i) => i)..shuffle(_random);
    } while (List.generate(n, (i) => i).join() == _order.join());
    _right = null;
  }

  void _check() {
    final right =
        List.generate(_order.length, (i) => i).join() == _order.join();
    setState(() {
      _right = right;
      if (right) _solved++;
    });
    Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      setState(() {
        if (_index + 1 < _sets!.length) {
          _index++;
          _shuffle();
        } else {
          _done = true;
          unawaited(JourneyProgress.record(widget.stage, _stars));
        }
      });
    });
  }

  int get _stars => min(3, _solved);

  /// Tests: puts the cards in the right order.
  @visibleForTesting
  void solveForTest() => setState(_order.sort);

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: const Color(0xFF1B2740),
      appBar: AppBar(
        title: Text('⏳ المرحلة ${widget.stage.number}: ترتيب الأحداث'),
        centerTitle: true,
      ),
      body: StageBackdrop(
        image: 'assets/backgrounds/stage_ordering.jpg',
        child: SafeArea(
          child: sets == null
              ? const Center(child: CircularProgressIndicator())
              : _done
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: StageResultCard(
                      stage: widget.stage,
                      stars: _stars,
                      hint: _solved == 0
                          ? 'لم يُرتَّب أي ترتيب صحيحًا. حاول مجددًا!'
                          : 'رتّبت $_solved من ${sets.length} صحيحًا.',
                      onNext: () => Navigator.pop(context, 'next'),
                      onMap: () => Navigator.pop(context),
                      onRetry: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute<String>(
                          builder: (_) => OrderingScreen(stage: widget.stage),
                        ),
                      ),
                    ),
                  ),
                )
              : _setView(sets[_index]),
        ),
      ),
    );
  }

  Widget _setView(OrderingSet set) {
    final checked = _right != null;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            '${_index + 1} / ${_sets!.length}',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 6),
          Text(
            set.prompt,
            key: const ValueKey('ordering-prompt'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, color: raceGold),
          ),
          const Text(
            'اسحب البطاقات من المقبض ⠿ لترتيبها من الأعلى إلى الأسفل',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ReorderableListView(
              buildDefaultDragHandles: false,
              onReorderItem: (from, to) {
                if (checked) return;
                setState(() => _order.insert(to, _order.removeAt(from)));
              },
              children: [
                for (var i = 0; i < _order.length; i++)
                  _card(
                    set,
                    i,
                    checked,
                    key: ValueKey('ordering-${_order[i]}'),
                  ),
              ],
            ),
          ),
          if (checked)
            Text(
              _right! ? 'ترتيب صحيح! ✅' : 'الترتيب الصحيح ظاهر بالأرقام ❌',
              style: TextStyle(
                fontSize: 20,
                color: _right! ? Colors.greenAccent : Colors.redAccent,
              ),
            )
          else
            FilledButton.icon(
              key: const ValueKey('ordering-check'),
              onPressed: _check,
              style: FilledButton.styleFrom(
                backgroundColor: raceGold,
                foregroundColor: const Color(0xFF21170D),
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.check),
              label: const Text('تحقّق', style: TextStyle(fontSize: 20)),
            ),
        ],
      ),
    );
  }

  Widget _card(
    OrderingSet set,
    int position,
    bool checked, {
    required Key key,
  }) {
    final item = _order[position];
    final (text, note) = set.items[item];
    final rightPlace = item == position;
    return Card(
      key: key,
      color: !checked
          ? const Color(0xFF2E3B57)
          : rightPlace
          ? Colors.green.shade700
          : Colors.red.shade700,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: checked
            ? CircleAvatar(
                backgroundColor: Colors.white,
                child: Text(
                  '${item + 1}',
                  style: const TextStyle(color: Colors.black),
                ),
              )
            : null,
        title: Text(
          text,
          style: const TextStyle(fontSize: 19, color: Colors.white),
        ),
        subtitle: checked && note != null
            ? Text(note, style: const TextStyle(color: Colors.white70))
            : null,
        trailing: checked
            ? null
            : ReorderableDragStartListener(
                index: position,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_indicator, color: raceGold, size: 30),
                ),
              ),
      ),
    );
  }
}
