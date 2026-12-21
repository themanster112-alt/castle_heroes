import 'dart:math';

/// A cell of the board: row and column.
typedef Cell = (int, int);

/// One arrow: a bent line of cells from its tail to its head. It leaves the
/// board straight ahead of its head, and only if nothing stands in the way.
class ArrowPiece {
  final List<Cell> cells;
  const ArrowPiece(this.cells);

  Cell get head => cells.last;

  /// The way the head points: the last step of the line.
  Cell get dir {
    final a = cells[cells.length - 2], b = cells.last;
    return (b.$1 - a.$1, b.$2 - a.$2);
  }
}

/// The board of the "سحب الأسهم" game: arrows to pull out one by one. An
/// arrow whose way out is blocked by another arrow bumps back.
class ArrowBoard {
  final int rows, cols;
  final List<ArrowPiece> pieces;
  final Set<int> removed = {};
  ArrowBoard(this.rows, this.cols, this.pieces);

  int get left => pieces.length - removed.length;
  bool get cleared => left == 0;

  bool inside(int r, int c) => r >= 0 && r < rows && c >= 0 && c < cols;

  /// The cells ahead of an arrow's head up to the edge of the board.
  List<Cell> ray(ArrowPiece p) {
    final out = <Cell>[];
    final (dr, dc) = p.dir;
    var r = p.head.$1 + dr, c = p.head.$2 + dc;
    while (inside(r, c)) {
      out.add((r, c));
      r += dr;
      c += dc;
    }
    return out;
  }

  /// The arrow that stands in the way of [index] now (null: free to leave).
  int? blocker(int index) {
    final ahead = ray(pieces[index]).toSet();
    for (var i = 0; i < pieces.length; i++) {
      if (i == index || removed.contains(i)) continue;
      if (pieces[i].cells.any(ahead.contains)) return i;
    }
    return null;
  }

  /// An arrow that can leave now (the hint).
  int? get free {
    for (var i = 0; i < pieces.length; i++) {
      if (!removed.contains(i) && blocker(i) == null) return i;
    }
    return null;
  }

  /// Pulls the arrow out; false (nothing changes) when it is blocked.
  bool pull(int index) {
    if (removed.contains(index) || blocker(index) != null) return false;
    removed.add(index);
    return true;
  }

  /// The arrows blocked at the start (more means a harder board).
  int get blockedAtStart {
    var n = 0;
    for (var i = 0; i < pieces.length; i++) {
      if (blocker(i) != null) n++;
    }
    return n;
  }

  /// Builds a board that can always be cleared. The arrows are placed in the
  /// order they will leave: a new arrow never stands on the way out of an
  /// arrow placed before it (those leave first), while its own way out may
  /// cross the earlier ones (they are gone by then).
  static ArrowBoard generate({
    required int rows,
    required int cols,
    required int count,
    required int maxLength,
    required Random random,
  }) {
    ArrowBoard? best;
    for (var attempt = 0; attempt < 40; attempt++) {
      final board = _once(rows, cols, count, maxLength, random);
      if (board.pieces.length >= count - 1 &&
          board.blockedAtStart * 3 >= board.pieces.length) {
        return board;
      }
      if (best == null || board.pieces.length > best.pieces.length) {
        best = board;
      }
    }
    return best!;
  }

  /// A dense board for the late stages: long, winding arrows packed until
  /// about [fill] of the cells are used. Any arrow may stand on another's way
  /// out, so long as the "must leave first" relations never loop (then some
  /// arrow can always leave, and the board can always be cleared).
  static ArrowBoard generateDense({
    required int rows,
    required int cols,
    required int maxLength,
    required double fill,
    required Random random,
  }) {
    final board = ArrowBoard(rows, cols, []);
    final owner = <Cell, int>{}; // cell -> the arrow standing on it
    final rayOf = <Cell, Set<int>>{}; // cell -> arrows whose way out crosses it
    final mustFirst = <Set<int>>[]; // arrow -> arrows that must leave before
    const steps = [(0, 1), (0, -1), (1, 0), (-1, 0)];
    final target = (rows * cols * fill).round();
    for (var tries = 0; tries < rows * cols * 40; tries++) {
      if (owner.length >= target) break;
      final start = (random.nextInt(rows), random.nextInt(cols));
      if (owner.containsKey(start)) continue;
      final length = 2 + random.nextInt(maxLength - 1);
      final cells = <Cell>[start];
      Cell? last;
      while (cells.length < length) {
        final (r, c) = cells.last;
        final options = [
          for (final (dr, dc) in steps)
            if (board.inside(r + dr, c + dc) &&
                !owner.containsKey((r + dr, c + dc)) &&
                !cells.contains((r + dr, c + dc)))
              (dr, dc),
        ];
        if (options.isEmpty) break;
        // Mostly straight on, now and then a turn.
        final step =
            last != null && options.contains(last) && random.nextInt(100) < 60
            ? last
            : options[random.nextInt(options.length)];
        last = step;
        cells.add((r + step.$1, c + step.$2));
      }
      if (cells.length < 2) continue;
      final piece = ArrowPiece(cells);
      final way = board.ray(piece);
      if (way.any(cells.contains)) continue;
      // Who this arrow waits for, and who waits for it.
      final waitsFor = {for (final cell in way) ?owner[cell]};
      final waiting = {for (final cell in cells) ...?rayOf[cell]};
      // A loop appears when something it waits for (even through others)
      // is waiting for it.
      final reach = <int>{};
      final stack = [...waitsFor];
      while (stack.isNotEmpty) {
        final a = stack.removeLast();
        if (reach.add(a)) stack.addAll(mustFirst[a]);
      }
      if (reach.any(waiting.contains)) continue;
      final index = board.pieces.length;
      board.pieces.add(piece);
      mustFirst.add(waitsFor);
      for (final other in waiting) {
        mustFirst[other].add(index);
      }
      for (final cell in cells) {
        owner[cell] = index;
      }
      for (final cell in way) {
        (rayOf[cell] ??= {}).add(index);
      }
    }
    return board;
  }

  static ArrowBoard _once(
    int rows,
    int cols,
    int count,
    int maxLength,
    Random random,
  ) {
    final board = ArrowBoard(rows, cols, []);
    final taken = <Cell>{}, rays = <Cell>{};
    const steps = [(0, 1), (0, -1), (1, 0), (-1, 0)];
    for (var tries = 0; tries < 600 && board.pieces.length < count; tries++) {
      final start = (random.nextInt(rows), random.nextInt(cols));
      if (taken.contains(start) || rays.contains(start)) continue;
      final length = 2 + random.nextInt(maxLength - 1);
      final cells = <Cell>[start];
      while (cells.length < length) {
        final (r, c) = cells.last;
        final options = [
          for (final (dr, dc) in steps)
            if (board.inside(r + dr, c + dc) &&
                !taken.contains((r + dr, c + dc)) &&
                !rays.contains((r + dr, c + dc)) &&
                !cells.contains((r + dr, c + dc)))
              (r + dr, c + dc),
        ];
        if (options.isEmpty) break;
        cells.add(options[random.nextInt(options.length)]);
      }
      if (cells.length < 2) continue;
      final piece = ArrowPiece(cells);
      final way = board.ray(piece);
      // Its way out must not run through its own body.
      if (way.any(cells.contains)) continue;
      board.pieces.add(piece);
      taken.addAll(cells);
      rays.addAll(way);
    }
    return board;
  }
}
