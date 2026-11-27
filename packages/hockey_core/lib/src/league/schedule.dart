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
