import 'dart:math';

/// The board of "فرز الألوان": tubes of coloured layers. A pour moves the top
/// run of one colour onto a tube that is empty or has the same colour on top
/// and has room; the stage is won when every tube is empty or full of a
/// single colour.
class SortPuzzle {
  final int capacity;
  final List<List<int>> tubes;

  SortPuzzle(this.capacity, List<List<int>> tubes)
    : tubes = [
        for (final t in tubes) [...t],
      ];

  SortPuzzle copy() => SortPuzzle(capacity, tubes);

  /// The same board with one more, empty, tube.
  SortPuzzle withEmptyTube() => SortPuzzle(capacity, [...tubes, <int>[]]);

  int get colors => tubes.expand((t) => t).toSet().length;

  bool get solved => _solved(tubes, capacity);

  /// The exact arrangement of the tubes (a plan is only good for this).
  String get arrangement => tubes.map((t) => t.join(',')).join('|');

  /// A new puzzle of [colors] colours in [colors] + [empty] tubes, shuffled
  /// until a solution is found (so it is always solvable).
  factory SortPuzzle.generate({
    required int colors,
    int empty = 2,
    int capacity = 4,
    required Random random,
  }) {
    while (true) {
      final balls = [
        for (var c = 0; c < colors; c++)
          for (var k = 0; k < capacity; k++) c,
      ]..shuffle(random);
      final tubes = <List<int>>[
        for (var t = 0; t < colors; t++)
          balls.sublist(t * capacity, (t + 1) * capacity),
        for (var t = 0; t < empty; t++) <int>[],
      ];
      // A tube that is already finished makes the stage too easy.
      if (tubes.any((t) => _uniformFull(t, capacity))) continue;
      final puzzle = SortPuzzle(capacity, tubes);
      if (puzzle.solution() != null) return puzzle;
    }
  }

  bool canPour(int from, int to) => _canPour(tubes, capacity, from, to);

  /// Pours [from] onto [to]; returns how many layers moved (0 = not allowed).
  int pour(int from, int to) {
    if (!canPour(from, to)) return 0;
    return _pour(tubes, capacity, from, to);
  }

  /// A way to finish from here (a list of pours), or null when the search
  /// gives up.
  List<(int, int)>? solution({int limit = 60000}) =>
      _search(limit: limit, complete: false).path;

  /// Whether the stage can still be finished from here: true or false when
  /// the search is sure, null when it ran out of patience. A stage with no
  /// pour left is a sure false.
  bool? solvable({int limit = 40000}) {
    if (solved) return true;
    if (_moves(tubes, capacity, complete: true).isEmpty) return false;
    final found = _search(limit: limit, complete: true);
    if (found.path != null) return true;
    return found.sure ? false : null;
  }

  /// The search; [complete] keeps every pour that could matter, so an empty
  /// answer that is [sure] proves there is no way out.
  ({List<(int, int)>? path, bool sure}) _search({
    required int limit,
    required bool complete,
  }) {
    final seen = <String>{};
    final path = <(int, int)>[];
    var nodes = 0;
    var gaveUp = false;
    final deepest = complete ? 1500 : 160;
    bool dfs(List<List<int>> state, int depth) {
      if (_solved(state, capacity)) return true;
      if (depth > deepest || ++nodes > limit) {
        gaveUp = true;
        return false;
      }
      if (!seen.add(_key(state))) return false;
      for (final (a, b) in _moves(state, capacity, complete: complete)) {
        final next = [
          for (final t in state) [...t],
        ];
        _pour(next, capacity, a, b);
        path.add((a, b));
        if (dfs(next, depth + 1)) return true;
        path.removeLast();
        if (gaveUp) return false;
      }
      return false;
    }

    final found = dfs(tubes, 0);
    return (path: found ? path : null, sure: !found && !gaveUp);
  }

  static bool _uniformFull(List<int> tube, int capacity) =>
      tube.length == capacity && tube.every((c) => c == tube.first);

  static bool _solved(List<List<int>> tubes, int capacity) =>
      tubes.every((t) => t.isEmpty || _uniformFull(t, capacity));

  static String _key(List<List<int>> tubes) =>
      (tubes.map((t) => t.join(',')).toList()..sort()).join('|');

  static bool _canPour(List<List<int>> tubes, int capacity, int from, int to) {
    if (from == to) return false;
    final a = tubes[from], b = tubes[to];
    if (a.isEmpty || b.length >= capacity) return false;
    return b.isEmpty || b.last == a.last;
  }

  static int _pour(List<List<int>> tubes, int capacity, int from, int to) {
    final a = tubes[from], b = tubes[to];
    final color = a.last;
    var moved = 0;
    while (a.isNotEmpty && a.last == color && b.length < capacity) {
      b.add(a.removeLast());
      moved++;
    }
    return moved;
  }

  /// Useful pours first: onto a same-colour top, then into an empty tube.
  /// Pouring a single-colour tube into an empty one is pointless.
  static List<(int, int)> _moves(
    List<List<int>> tubes,
    int capacity, {
    bool complete = false,
  }) {
    final onto = <(int, int)>[], empty = <(int, int)>[];
    for (var a = 0; a < tubes.length; a++) {
      final from = tubes[a];
      if (from.isEmpty) continue;
      final uniform = from.every((c) => c == from.first);
      var triedEmpty = false;
      for (var b = 0; b < tubes.length; b++) {
        if (!_canPour(tubes, capacity, a, b)) continue;
        if (tubes[b].isEmpty) {
          if (uniform || triedEmpty) continue;
          triedEmpty = true;
          empty.add((a, b));
        } else {
          // Taking a short pile onto a longer one beats the other way round.
          if (!complete && uniform && from.length > tubes[b].length) continue;
          onto.add((a, b));
        }
      }
    }
    return [...onto, ...empty];
  }
}
