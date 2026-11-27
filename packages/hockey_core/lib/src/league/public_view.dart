/// What one manager is allowed to see of the world. This is the only route from
/// the server's [League] to a client, so anything secret must stay out of it.
library;

import '../client/league_view.dart';
import '../codec.dart';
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

Map<String, dynamic> publicLeague(
        League league, String viewerTeamId, Map<String, String> managers) =>
    {
      'userTeam': viewerTeamId,
      'config': league.config.toJson(),
      'world': league.worldMs,
      'season': league.season,
      'phase': league.phase.name,
      'currentRound': league.currentRoundIndex,
      'nextSeasonStart': league.nextSeasonStartMs,
      'teams': [
        for (final t in league.teams)
          teamToJson(t, private: t.id == viewerTeamId)
      ],
      // What a free agent asks is public, so that anyone can bid.
      'freeAgents': [
        for (final p in league.freeAgents)
          {
            ...playerToJson(p, private: false),
            'asking': [p.asking!.salary, p.asking!.years],
          }
      ],
      // Only the viewer's own bids.
      'bids': {
        for (final e in (league.bids[viewerTeamId] ?? const {}).entries)
          e.key: [e.value.salary, e.value.years]
      },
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
    };
