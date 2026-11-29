/// Round-robin pairings by the circle method, as (home, away) index pairs.
/// Each repeat of the cycle swaps who hosts.
List<List<(int, int)>> roundRobin(int teams, int cycles) {
  assert(teams.isEven);
  final order = List.generate(teams, (i) => i);
  final single = <List<(int, int)>>[];
  for (var r = 0; r < teams - 1; r++) {
    single.add([
      for (var i = 0; i < teams ~/ 2; i++)
        // Alternate hosting so nobody gets long home or road streaks.
        (r + i).isEven
            ? (order[i], order[teams - 1 - i])
            : (order[teams - 1 - i], order[i])
    ]);
    order.insert(1, order.removeLast());
  }
  return [
    for (var c = 0; c < cycles; c++)
      for (final round in single)
        [for (final g in round) c.isEven ? g : (g.$2, g.$1)]
  ];
}

/// Pairings for two divisions of equal size, as (home, away) index pairs.
/// [division] gives each index's division, 0 or 1. Each club plays the others in
/// its own division twice, and each club in the other division once. In every
/// round each club plays at most once.
List<List<(int, int)>> divisionRoundRobin(List<int> division) {
  final sides = [
    for (var d = 0; d < 2; d++)
      [for (var i = 0; i < division.length; i++) if (division[i] == d) i]
  ];
  final size = sides[0].length;
  assert(sides[1].length == size && size.isEven);

  // The circle method inside one division: each club meets each rival once.
  List<List<(int, int)>> within(List<int> side) {
    final order = [...side];
    final rounds = <List<(int, int)>>[];
    for (var r = 0; r < size - 1; r++) {
      rounds.add([
        for (var i = 0; i < size ~/ 2; i++)
          (r + i).isEven
              ? (order[i], order[size - 1 - i])
              : (order[size - 1 - i], order[i])
      ]);
      order.insert(1, order.removeLast());
    }
    return rounds;
  }

  final east = within(sides[0]);
  final west = within(sides[1]);
  // Each rival is met twice inside the division, and the second time the hosts
  // swap. Every such round has games in both divisions.
  final inside = [
    for (var repeat = 0; repeat < 2; repeat++)
      for (var r = 0; r < size - 1; r++)
        [
          for (final g in [...east[r], ...west[r]])
            repeat.isEven ? g : (g.$2, g.$1)
        ]
  ];
  // Across the divisions each club meets each club once. Round k pairs the
  // i-th club of one division with the (i + k)-th of the other.
  final across = [
    for (var k = 0; k < size; k++)
      [
        for (var i = 0; i < size; i++)
          (i + k).isEven
              ? (sides[0][i], sides[1][(i + k) % size])
              : (sides[1][(i + k) % size], sides[0][i])
      ]
  ];
  // Spread the rounds across the divisions through the season.
  final total = inside.length + across.length;
  final rounds = List<List<(int, int)>?>.filled(total, null);
  for (var k = 0; k < across.length; k++) {
    rounds[k * total ~/ across.length] = across[k];
  }
  var next = 0;
  for (var i = 0; i < total; i++) {
    rounds[i] ??= inside[next++];
  }
  return [for (final round in rounds) round!];
}
