// Game updates go to every manager's inbox once, and only once.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/updates.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;

/// The inbox notices for updates, sent to every club.
List<NewsItem> notices(League league) => [
      for (final n in league.news)
        if (n.teamId == null &&
            gameUpdates.any((u) => u.title == n.text))
          n
    ];

League restart(League league, {required bool old}) {
  final state = jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
  if (old) state.remove('announced');
  return League.fromState(state,
      secret: league.secret,
      resultFor: (season, id) => throw StateError('none'));
}

void main() {
  test('a new world has nothing to announce', () {
    final league = newLeague('updates-new');
    league.announceUpdates();
    expect(notices(league), isEmpty);
  });

  test('an older world is told about each update it has not seen, once', () {
    final league = restart(newLeague('updates-old'), old: true);
    league.announceUpdates();

    final sent = notices(league);
    // The newest notice is at the top of the inbox.
    expect(sent.map((n) => n.text), [
      for (final u in gameUpdates.reversed)
        if (u.id > unnoticedUpdates) u.title
    ]);
    for (final n in sent) {
      expect(n.lines, isNotEmpty, reason: n.text);
    }

    // Saved, so the next start tells nobody again.
    final again = restart(league, old: false);
    again.announceUpdates();
    expect(notices(again), hasLength(sent.length));
  });
}
