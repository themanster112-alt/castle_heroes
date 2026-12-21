import 'dart:math';

/// One round of "جمع الهدف": tiles with numbers, and a target. Some of the
/// tiles add up to the target (there may be more than one way).
class SumRound {
  final int target;
  final List<int> tiles;

  /// Indices of one way to the target.
  final List<int> solution;
  const SumRound(this.target, this.tiles, this.solution);

  int sumOf(Iterable<int> picked) => picked.fold(0, (a, i) => a + tiles[i]);

  /// A way to the target that holds every tile of [chosen] (the player's
  /// tiles so far), or null if there is none.
  List<int>? waysFrom(Set<int> chosen) {
    final n = tiles.length;
    for (var mask = 1; mask < 1 << n; mask++) {
      var sum = 0;
      var ok = true;
      for (final c in chosen) {
        if (mask & (1 << c) == 0) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      final picked = [
        for (var i = 0; i < n; i++)
          if (mask & (1 << i) != 0) i,
      ];
      sum = sumOf(picked);
      if (sum == target) return picked;
    }
    return null;
  }

  /// How far the game goes with the stage's cycle (every seven sections).
  /// Children: targets in fives, up to 20, then 30, then 40. Adults: up to
  /// 40, then 60, then 100.
  static ({int maxTarget, int maxTile, int tiles, int parts}) levelFor({
    required bool child,
    required int cycle,
  }) {
    final c = min(cycle, 8);
    if (child) {
      return (
        maxTarget: c < 2
            ? 20
            : c < 4
            ? 30
            : 40,
        maxTile: c < 4 ? 9 : 15,
        tiles: 6 + min(3, c ~/ 2),
        parts: c < 2 ? 2 : 3,
      );
    }
    return (
      maxTarget: c < 2
          ? 40
          : c < 4
          ? 60
          : 100,
      maxTile: c < 2
          ? 15
          : c < 4
          ? 25
          : 40,
      tiles: 8 + min(4, c ~/ 2),
      parts: c < 2
          ? 2
          : c < 4
          ? 3
          : 4,
    );
  }

  static SumRound generate({
    required bool child,
    required int cycle,
    required Random random,
  }) {
    final level = levelFor(child: child, cycle: cycle);
    // Children's targets are whole fives (10, 15, 20…); adults' any number.
    int target() {
      if (child) {
        final steps = level.maxTarget ~/ 5;
        // The first castles keep to the small ones.
        return 5 * (1 + random.nextInt(steps));
      }
      final low = 10;
      return low + random.nextInt(level.maxTarget - low + 1);
    }

    while (true) {
      final t = target();
      var parts = level.parts;
      // Enough parts that each stays within the biggest tile.
      while (parts * level.maxTile < t + parts) {
        parts++;
      }
      if (parts > 6 || t < parts + 1) continue;
      final values = <int>[];
      var tries = 0;
      while (values.length < parts && tries++ < 300) {
        values.clear();
        var left = t;
        for (var i = 0; i < parts - 1; i++) {
          final room = parts - 1 - i;
          final low = max(1, left - level.maxTile * room);
          final high = min(level.maxTile, left - room);
          if (high < low) break;
          final v = low + random.nextInt(high - low + 1);
          values.add(v);
          left -= v;
        }
        if (values.length == parts - 1 && left >= 1 && left <= level.maxTile) {
          values.add(left);
        } else {
          values.clear();
        }
      }
      if (values.length != parts) continue;
      final tiles = [...values];
      while (tiles.length < level.tiles) {
        final v = 1 + random.nextInt(level.maxTile);
        // No tile alone is the target.
        if (v != t) tiles.add(v);
      }
      final order = List<int>.generate(tiles.length, (i) => i)..shuffle(random);
      final shuffled = [for (final i in order) tiles[i]];
      final solution = [for (var k = 0; k < parts; k++) order.indexOf(k)]
        ..sort();
      return SumRound(t, shuffled, solution);
    }
  }
}
