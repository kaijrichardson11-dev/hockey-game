/// What one manager is allowed to see of the world. This is the only route from
/// the server's [League] to a client, so anything secret must stay out of it.
library;

import '../client/league_view.dart';
import '../codec.dart';
import '../models/player.dart';
import 'league.dart';

Map<String, dynamic> publicFixture(Fixture f) {
  final sim = f.sim;
  final result = f.result;
  final status = result != null
      ? GameStatus.finished
      : sim != null
          ? GameStatus.live
          : GameStatus.scheduled;
  return {
    'id': f.id,
    'home': f.homeId,
    'away': f.awayId,
    'status': status.name,
    'homeGoals': result?.home.goals ?? sim?.home.goals,
    'awayGoals': result?.away.goals ?? sim?.away.goals,
    'clock': result?.clockLabel ?? sim?.clockLabel,
  };
}

/// A player as [viewer] may know them: never an exact overall, only what their
/// scouts make of it. The overall sent is the middle of that estimate, or zero
/// for someone they have not watched.
Map<String, dynamic> _assessed(League league, String viewer, Player p,
    Map<String, dynamic> json) {
  // Only a manager sees their scouts' work. Computer clubs' scouts are theirs
  // alone.
  final report =
      league.managed.contains(viewer) ? league.reportOn(viewer, p) : null;
  final shown = report?.mid ?? 0;
  return {
    ...json,
    'overall': shown,
    'startOverall': shown,
    'ratingHistory': const [],
    if (report != null) 'report': report.toJson(),
  };
}

Map<String, dynamic> _hidden(
    League league, String viewer, Map<String, dynamic> team) {
  final real = league.team(team['id'] as String);
  List<Map<String, dynamic>> through(Object? list, List<Player> players) => [
        for (final json in list as List)
          _assessed(league, viewer,
              players.firstWhere((p) => p.id == (json as Map)['id']),
              (json as Map).cast<String, dynamic>())
      ];
  return {
    ...team,
    'roster': through(team['roster'], real.roster),
    if (team['prospects'] != null)
      'prospects': through(team['prospects'], real.prospects),
  };
}

Map<String, dynamic> publicLeague(
        League league, String viewerTeamId, Map<String, String> managers) =>
    {
      'userTeam': viewerTeamId,
      'config': league.config.toJson(),
      'world': league.worldMs,
      'launched': league.launched,
      'season': league.season,
      'phase': league.phase.name,
      'currentRound': league.currentRoundIndex,
      'nextSeasonStart': league.nextSeasonStartMs,
      'power': league.powerOrder(),
      'divisions': league.divisions(),
      'teams': [
        for (final t in league.teams)
          _hidden(league, viewerTeamId,
              teamToJson(t, private: t.id == viewerTeamId))
      ],
      // What they will sign for is for bidders to guess.
      'freeAgents': [
        // By name: the order they are kept in would say who is best.
        for (final p in [...league.freeAgents]
          ..sort((a, b) => a.lastName != b.lastName
              ? a.lastName.compareTo(b.lastName)
              : a.id.compareTo(b.id)))
          _assessed(league, viewerTeamId, p, playerToJson(p, private: false))
      ],
      'picks': league.pickOwners,
      // Only the viewer's own game reviews.
      'reviews': [
        for (final r in league.reviews[viewerTeamId] ?? const [])
          r.toJson()
      ],
      'firstDraft': league.firstDraftSeason,
      // Only the viewer's own bids.
      'bids': {
        for (final e in (league.bids[viewerTeamId] ?? const {}).entries)
          e.key: [e.value.salary, e.value.years]
      },
      'offers': [
        for (final o in league.tradeOffers)
          if (o.involves(viewerTeamId)) o.toJson()
      ],
      'candidates': [
        for (final m in league.candidatesFor(viewerTeamId)) m.toJson()
      ],
      'draftClass': [
        for (final p in league.prospects)
          {
            ..._assessed(league, viewerTeamId, p.player,
                playerToJson(p.player, private: false)),
            'minorLeague': p.league,
            'club': p.club,
          }
      ],
      'draft': league.draft?.toJson(),
      'scoutCandidates': [
        for (final s in league.scoutsFor(viewerTeamId)) s.toJson()
      ],
      'managers': managers,
      'ready': league.ready.toList(),
      'rounds': [
        for (final r in league.rounds)
          {
            'index': r.index,
            'label': r.label,
            'start': r.startMs,
            'opened': r.opened,
            'games': [for (final f in r.games) publicFixture(f)],
          }
      ],
      'series': [for (final s in league.series) s.toJson()],
      'news': [for (final n in league.newsFor(viewerTeamId)) n.toJson()],
      'champions': [for (final c in league.champions) c.toJson()],
      'awards': [for (final a in league.awards) a.toJson()],
      'teamSeasons': [for (final s in league.teamSeasons) s.toJson()],
      'hallOfFame': [for (final h in league.hallOfFame) h.toJson()],
    };
