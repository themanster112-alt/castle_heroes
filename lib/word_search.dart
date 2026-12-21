import 'dart:math';

import 'arrow_puzzle.dart' show Cell;

/// The grid of "تركيب الكلمات": the words hidden in straight lines among
/// random letters. A line may run in any of the directions given, so a word
/// can be read backwards, sideways or along a diagonal.
class WordGrid {
  final int size;
  final List<List<String>> letters;

  /// Where each word starts and which way it runs (row and column steps).
  final Map<String, ({Cell start, Cell dir})> places;
  WordGrid(this.size, this.letters, this.places);

  /// Horizontal words read from the right (Arabic) and vertical from the top.
  static const childDirections = [(0, -1), (1, 0)];
  static const childHardDirections = [(0, -1), (1, 0), (1, -1)];
  static const allDirections = [
    (0, -1),
    (0, 1),
    (1, 0),
    (-1, 0),
    (1, -1),
    (1, 1),
    (-1, -1),
    (-1, 1),
  ];

  /// The lines a stage allows. Few directions keep the search easy (the game
  /// is about guessing the words from the picture, not hunting for letters),
  /// but the words run both ways, across and down: right-to-left and
  /// left-to-right, downwards and upwards. Grown-ups get the two diagonals
  /// from the fifth cycle.
  static List<Cell> directionsFor({required bool child, required int cycle}) =>
      child || cycle < 4
      ? straightDirections
      : [...straightDirections, (1, -1), (-1, 1)];

  static const straightDirections = [(0, -1), (0, 1), (1, 0), (-1, 0)];

  static const _fill = 'اااالللممننوويييررتتبعععههككددسسففققحجشصطخزغذثضظ';

  static WordGrid generate(
    List<String> words,
    int size,
    List<Cell> directions,
    Random random,
  ) {
    for (var attempt = 0; attempt < 200; attempt++) {
      final grid = _try(words, size, directions, random);
      if (grid != null) return grid;
    }
    throw StateError('could not place $words');
  }

  /// The smallest grid that holds the words: as wide as the longest word,
  /// plus [extra], growing by one only when the words do not fit.
  static WordGrid smallest(
    List<String> words,
    List<Cell> directions,
    Random random, {
    int extra = 0,
  }) {
    final longest = words.map((w) => w.length).reduce(max);
    for (var e = extra; ; e++) {
      try {
        return generate(words, longest + e, directions, random);
      } on StateError {
        if (e >= extra + 3) rethrow;
      }
    }
  }

  static WordGrid? _try(
    List<String> words,
    int size,
    List<Cell> directions,
    Random random,
  ) {
    final cells = List.generate(size, (_) => List<String?>.filled(size, null));
    final places = <String, ({Cell start, Cell dir})>{};
    final byLength = List.of(words)..sort((a, b) => b.length - a.length);
    for (final word in byLength) {
      final chars = word.split('');
      var placed = false;
      for (var tries = 0; tries < 300 && !placed; tries++) {
        final dir = directions[random.nextInt(directions.length)];
        final (dr, dc) = dir;
        final r = random.nextInt(size), c = random.nextInt(size);
        final er = r + dr * (chars.length - 1),
            ec = c + dc * (chars.length - 1);
        if (er < 0 || er >= size || ec < 0 || ec >= size) continue;
        var fits = true;
        for (var k = 0; k < chars.length && fits; k++) {
          final have = cells[r + dr * k][c + dc * k];
          fits = have == null || have == chars[k];
        }
        if (!fits) continue;
        for (var k = 0; k < chars.length; k++) {
          cells[r + dr * k][c + dc * k] = chars[k];
        }
        places[word] = (start: (r, c), dir: dir);
        placed = true;
      }
      if (!placed) return null;
    }
    // The filler uses letters the words do not: every letter that belongs to
    // a word then stands out as part of one.
    final used = words.expand((w) => w.split('')).toSet();
    var pool = _fill.split('').where((c) => !used.contains(c)).toList();
    if (pool.length < 8) pool = _fill.split('');
    final letters = [
      for (final row in cells)
        [for (final c in row) c ?? pool[random.nextInt(pool.length)]],
    ];
    return WordGrid(size, letters, places);
  }

  /// The cells of a straight line from [start], [steps] cells long.
  List<Cell> line(Cell start, Cell dir, int steps) => [
    for (var k = 0; k <= steps; k++)
      (start.$1 + dir.$1 * k, start.$2 + dir.$2 * k),
  ];

  String read(List<Cell> cells) => cells.map((c) => letters[c.$1][c.$2]).join();

  /// The line a finger makes from [from] towards [to] (in cell units, the
  /// centre of a cell is at +.5): snapped to the nearest of the eight
  /// directions and kept inside the grid.
  List<Cell> selection(Cell from, double dx, double dy) {
    final length = sqrt(dx * dx + dy * dy);
    if (length < .5) return [from];
    // dx grows to the right (columns), dy downwards (rows).
    Cell best = allDirections.first;
    var bestDot = -2.0;
    for (final d in allDirections) {
      final norm = sqrt((d.$1 * d.$1 + d.$2 * d.$2).toDouble());
      final dot = (d.$2 * dx + d.$1 * dy) / norm / length;
      if (dot > bestDot) {
        bestDot = dot;
        best = d;
      }
    }
    final norm = sqrt((best.$1 * best.$1 + best.$2 * best.$2).toDouble());
    var steps = ((best.$2 * dx + best.$1 * dy) / norm / norm).round();
    steps = max(0, steps);
    final out = <Cell>[];
    for (var k = 0; k <= steps; k++) {
      final r = from.$1 + best.$1 * k, c = from.$2 + best.$2 * k;
      if (r < 0 || r >= size || c < 0 || c >= size) break;
      out.add((r, c));
    }
    return out;
  }
}
