import 'package:hockey_core/src/league/schedule.dart';
import 'package:test/test.dart';

void main() {
  // Sixteen clubs, the first eight in division 0 and the rest in division 1.
  final division = [for (var i = 0; i < 16; i++) i < 8 ? 0 : 1];

  test('each club plays its division twice and the other division once', () {
    final rounds = divisionRoundRobin(division);
    expect(rounds, hasLength(22));
    for (final round in rounds) {
      // Every club plays once in every round: eight games, sixteen clubs.
      expect({for (final (home, away) in round) ...[home, away]}, hasLength(16));
    }
    for (var club = 0; club < 16; club++) {
      final met = <int>[];
      for (final round in rounds) {
        for (final (home, away) in round) {
          if (home == club) met.add(away);
          if (away == club) met.add(home);
        }
      }
      expect(met, hasLength(22), reason: 'club $club');
      for (var other = 0; other < 16; other++) {
        if (other == club) continue;
        expect(met.where((m) => m == other).length,
            division[other] == division[club] ? 2 : 1,
            reason: 'club $club against $other');
      }
    }
  });

  test('the division rounds host both ways for a rival', () {
    final rounds = divisionRoundRobin(division);
    final hosts = <String, List<int>>{};
    for (final round in rounds) {
      for (final (home, away) in round) {
        final key = home < away ? '$home-$away' : '$away-$home';
        hosts.putIfAbsent(key, () => []).add(home);
      }
    }
    for (final entry in hosts.entries) {
      final a = int.parse(entry.key.split('-')[0]);
      final b = int.parse(entry.key.split('-')[1]);
      if (division[a] == division[b]) {
        // Met twice inside the division, with each club at home once.
        expect(entry.value.toSet(), {a, b}, reason: entry.key);
      } else {
        expect(entry.value, hasLength(1), reason: entry.key);
      }
    }
  });
}
