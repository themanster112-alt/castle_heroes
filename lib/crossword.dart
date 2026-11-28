import 'dart:math';

/// One word on the crossword: its first cell and direction. Columns grow in
/// reading order (shown right to left for Arabic); rows grow downwards.
class Placement {
  final String word;
  final int row, col;
  final bool across;
  const Placement(this.word, this.row, this.col, this.across);

  List<String> get letters => word.split('');

  /// The cell of letter [i] as (row, col).
  (int, int) cell(int i) => across ? (row, col + i) : (row + i, col);

  Iterable<(int, int)> get cells sync* {
    for (var i = 0; i < letters.length; i++) {
      yield cell(i);
    }
  }
}

/// Words laid out as a small crossword: each word crosses an earlier one on
/// a shared letter where it can (the most crossings and the most compact
/// grid win); a word that crosses nothing goes on its own row below.
/// Rows and columns start at 0.
List<Placement> crosswordLayout(List<String> words) {
  final longest = [...words]
    ..sort(
      (a, b) => b.length != a.length
          ? b.length.compareTo(a.length)
          : words.indexOf(a).compareTo(words.indexOf(b)),
    );
  // Each word may start the grid; the layout with the fewest words alone,
  // then the smallest, wins.
  List<Placement>? best;
  var bestScore = 1 << 30;
  for (final first in longest) {
    final (layout, alone, area) = _layout([
      first,
      ...longest.where((w) => w != first),
    ]);
    final score = alone * 1000 + area;
    if (score < bestScore) {
      bestScore = score;
      best = layout;
    }
  }
  return best ?? const [];
}

(List<Placement>, int, int) _layout(List<String> order) {
  final placed = <Placement>[];
  final grid = <(int, int), String>{};
  // Cells already part of an across word, and of a down word.
  final acrossCells = <(int, int)>{}, downCells = <(int, int)>{};

  bool fits(Placement p) {
    final letters = p.letters;
    var crossings = 0;
    for (var i = 0; i < letters.length; i++) {
      final at = p.cell(i);
      final there = grid[at];
      if (there != null) {
        if (there != letters[i]) return false;
        // A word may only cross another, never lie along (or inside) one:
        // "جمع" inside "مجمع" had no cells of its own.
        if ((p.across ? acrossCells : downCells).contains(at)) return false;
        crossings++;
        continue;
      }
      // An empty cell must not touch other letters beside the word.
      final (r, c) = at;
      final sides = p.across
          ? [(r - 1, c), (r + 1, c)]
          : [(r, c - 1), (r, c + 1)];
      if (sides.any(grid.containsKey)) return false;
    }
    // Nothing right before or after the word.
    final before = p.across ? (p.row, p.col - 1) : (p.row - 1, p.col);
    final after = p.cell(letters.length);
    if (grid.containsKey(before) || grid.containsKey(after)) return false;
    return crossings > 0 && crossings < letters.length;
  }

  void put(Placement p) {
    placed.add(p);
    for (var i = 0; i < p.letters.length; i++) {
      grid[p.cell(i)] = p.letters[i];
      (p.across ? acrossCells : downCells).add(p.cell(i));
    }
  }

  (int, int, int, int) bounds([Placement? extra]) {
    final cells = [...grid.keys, if (extra != null) ...extra.cells];
    return (
      cells.map((c) => c.$1).reduce(min),
      cells.map((c) => c.$2).reduce(min),
      cells.map((c) => c.$1).reduce(max),
      cells.map((c) => c.$2).reduce(max),
    );
  }

  final waiting = <String>[];
  Placement? cross(String word) {
    Placement? best;
    var bestScore = double.infinity;
    for (final other in placed) {
      for (var j = 0; j < other.letters.length; j++) {
        for (var i = 0; i < word.length; i++) {
          if (word[i] != other.letters[j]) continue;
          final (r, c) = other.cell(j);
          final p = other.across
              ? Placement(word, r - i, c, false)
              : Placement(word, r, c - i, true);
          if (!fits(p)) continue;
          var crossings = 0;
          for (final cell in p.cells) {
            if (grid.containsKey(cell)) crossings++;
          }
          final (top, left, bottom, right) = bounds(p);
          final height = bottom - top + 1, width = right - left + 1;
          // Compact, not too wide for a phone, many crossings.
          final score =
              height * width +
              max(0, width - 7) * 12 +
              max(0, height - 8) * 12 -
              crossings * 6;
          if (score < bestScore) {
            bestScore = score.toDouble();
            best = p;
          }
        }
      }
    }
    return best;
  }

  for (final word in order) {
    if (placed.isEmpty) {
      put(Placement(word, 0, 0, true));
      continue;
    }
    final best = cross(word);
    if (best != null) {
      put(best);
    } else {
      waiting.add(word);
    }
  }

  // Words that crossed nothing try again now that more are down; the rest
  // go on their own rows below.
  var alone = 0;
  for (final word in waiting) {
    final p = cross(word);
    if (p != null) {
      put(p);
    } else {
      alone++;
      final (_, left, bottom, _) = bounds();
      put(Placement(word, bottom + 2, left, true));
    }
  }
  // Start at row 0, column 0.
  final (top, left, bottom, right) = bounds();
  return (
    [
      for (final p in placed)
        Placement(p.word, p.row - top, p.col - left, p.across),
    ],
    alone,
    (bottom - top + 1) * (right - left + 1),
  );
}
