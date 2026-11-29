// Awards, the history of each club, and the hall of fame.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague, startNextSeason;
import 'draft_test.dart' show reachDraft;

void main() {
  test('each season gives the five awards, and every club a season line', () {
    final league = newLeague('history-awards');
    reachDraft(league);
    final season = league.season;

    final awarded = league.awards.where((a) => a.season == season).toList();
    expect({for (final a in awarded) a.title}, {
      'Scoring champion',
      'Most valuable player',
      'Best defenseman',
      'Rookie of the year',
      'Top goalie',
    });
    // Each award is for a player on the club named with it.
    for (final a in awarded) {
      final club = league.teams.firstWhere((t) => t.name == a.teamName);
      expect(club.roster.any((p) => p.id == a.playerId), isTrue, reason: a.name);
      expect(a.detail, isNotEmpty);
    }

    final lines =
        league.teamSeasons.where((s) => s.season == season).toList();
    expect(lines, hasLength(league.teams.length));
    expect(lines.where((s) => s.result == 'Champions'), hasLength(1));
    expect(lines.where((s) => s.result == 'Missed the playoffs'),
        isNotEmpty);
    for (final s in lines) {
      final club = league.teams.firstWhere((t) => t.id == s.teamId);
      expect(s.wins + s.losses + s.otLosses, club.record.gp,
          reason: s.teamName);
    }
  });

  test('the hall of fame takes in only players who earned it', () {
    final league = newLeague('history-hall');
    for (var year = 0; year < 8 && league.hallOfFame.isEmpty; year++) {
      startNextSeason(league);
    }
    expect(league.hallOfFame, isNotEmpty,
        reason: 'no one retired with an award or a career to match');
    for (final h in league.hallOfFame) {
      expect(h.awards > 0 || h.points >= hallOfFamePoints, isTrue,
          reason: h.name);
    }
  });

  test('awards, club seasons and the hall of fame survive a save', () {
    final league = newLeague('history-save');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
    final award = SeasonAward(1, 'Scoring champion', 'p1', 'Ann Lee',
        'Redwater Rams', '60 points in 15 games (20 goals)');
    final club = TeamSeason(1, 't0', 'Aurora Bay Wardens', 9, 4, 2, 20,
        'Champions');
    final hall = HallOfFameEntry(
        1, 'p2', 'Bo Kim', 'C', 'Summit Krakens', 90, 40, 80, 1);
    state['awards'] = [award.toJson()];
    state['teamSeasons'] = [club.toJson()];
    state['hallOfFame'] = [hall.toJson()];

    final loaded = League.fromState(state,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    expect(jsonEncode([for (final a in loaded.awards) a.toJson()]),
        jsonEncode([award.toJson()]));
    expect(jsonEncode([for (final s in loaded.teamSeasons) s.toJson()]),
        jsonEncode([club.toJson()]));
    expect(jsonEncode([for (final h in loaded.hallOfFame) h.toJson()]),
        jsonEncode([hall.toJson()]));
    // And they are kept when the world is saved again.
    final again = loaded.toState();
    expect(jsonEncode(again['awards']), jsonEncode([award.toJson()]));
    expect(jsonEncode(again['hallOfFame']), jsonEncode([hall.toJson()]));
  });
}
