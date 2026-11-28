// ignore_for_file: avoid_print
/// Trade experiments through the real League engine.
///
/// probe <firstSeed> <lastSeed>
///   For each seed, sends single trade proposals from the subject club ('t0')
///   to computer clubs and prints one CSV row per proposal, with the answer and
///   the reason. Each proposal is made in a fresh league, because an accepted
///   trade changes the league it is made in. Refusals change nothing.
///
/// season <strategy> <firstSeed> <lastSeed>
///   Makes up to two trades at the start of a season, then plays the regular
///   season. Prints the same CSV as season_sims.dart, so season_compare.dart
///   can pair it with a stand_pat run on the same seeds.
///   Strategies:
///     stand_pat      no trades
///     pick_for_vet   a first-round pick for the best accepted club player aged 30+
///     young_for_star the best player aged 24 or under for the best accepted
///                    player at least five overall points better
///
/// Run from the project root, for example:
///   dart run docs/strategy-sims/trade_sims.dart probe 1 40
///   dart run docs/strategy-sims/trade_sims.dart season pick_for_vet 1 400
import 'dart:io';
import 'dart:math' as math;

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/contracts.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/models/team.dart';

League _fresh(int seed) {
  final league = League.create(secret: 'trade-$seed');
  league.applyCommand({'type': 'claim', 'team': 't0'});
  return league;
}

/// Subject's player in the same position group as [p] whose overall is closest
/// to [target].
Player? _closestSameGroup(Team subject, Player p, int target) {
  bool same(Player q) {
    if (p.position == Position.g) return q.position == Position.g;
    if (p.position == Position.d) return q.position == Position.d;
    return q.position.isForward;
  }

  final options = subject.roster.where(same).toList()
    ..sort((a, b) =>
        (a.overall - target).abs().compareTo((b.overall - target).abs()));
  return options.isEmpty ? null : options.first;
}

/// Sends one proposal from the subject. Returns the outcome and the reason.
/// An accepted trade is carried out by the engine, so call this on a league
/// that may change.
(String, String) _ask(League league, String club, String give, String get) {
  try {
    final (_, reply) = league.proposeTrade('t0', club, [give], [get]);
    if (reply.outcome == TradeOutcome.done) return ('accepted', '');
    final m = reply.message;
    if (m.contains('weaken')) return ('refused', 'would weaken their lineup');
    if (m.contains('room under the cap')) return ('refused', 'cap');
    if (m.contains('want more')) return ('refused', 'not enough value');
    return ('refused', m);
  } on ArgumentError catch (e) {
    return ('invalid', '${e.message}'.replaceAll(',', ';'));
  }
}

void _probe(int first, int last) {
  print('seed,kind,bOverall,bAge,bBargain,aOverall,diff,outcome,reason');
  for (var seed = first; seed <= last; seed++) {
    final base = _fresh(seed);
    final subject = base.team('t0');
    final computer = [
      for (final t in base.teams)
        if (t.id != 't0') ...t.roster.map((p) => (t.id, p))
    ];
    // Twelve computer players per seed, drawn the same way every time.
    computer.shuffle(math.Random(seed));
    for (final (club, b) in computer.take(12)) {
      final bargain = marketSalary(b.overall, b.age) - b.contract.salary;
      for (final d in const [-4, 0, 4, 8]) {
        final a = _closestSameGroup(subject, b, b.overall - d);
        if (a == null) continue;
        final (outcome, reason) = _ask(_fresh(seed), club, a.id, b.id);
        print('$seed,player,${b.overall},${b.age},$bargain,${a.overall},'
            '${b.overall - a.overall},$outcome,$reason');
      }
      final pick = base.pickBook
          .heldBy('t0', 1)
          .where((p) => p.round == 1)
          .firstOrNull;
      if (pick != null) {
        final probe = _fresh(seed);
        final live = probe.pickBook
            .heldBy('t0', 1)
            .firstWhere((p) => p.round == 1);
        final (outcome, reason) = _ask(probe, club, live.id, b.id);
        print('$seed,pick,${b.overall},${b.age},$bargain,,,'
            '$outcome,$reason');
      }
    }
  }
}

void _season(String strategy, int first, int last) {
  print('seed,points,wins,gf,ga,goalieShots,goalieGoals,backupStarts');
  for (var seed = first; seed <= last; seed++) {
    final league = _fresh(seed);
    var trades = 0;
    if (strategy == 'pick_for_vet') {
      final computer = [
        for (final t in league.teams)
          if (t.id != 't0') ...t.roster.map((p) => (t.id, p))
      ]..sort((a, b) => b.$2.overall.compareTo(a.$2.overall));
      final picks = league.pickBook
          .heldBy('t0', 1)
          .where((p) => p.round == 1)
          .map((p) => p.id)
          .toList();
      for (final pickId in picks) {
        if (trades >= 2) break;
        for (final (club, b) in computer) {
          if (b.age < 30) continue;
          final (outcome, _) = _ask(league, club, pickId, b.id);
          if (outcome == 'accepted') {
            trades++;
            break;
          }
        }
      }
    } else if (strategy == 'young_for_star') {
      for (var n = 0; n < 2; n++) {
        final subject = league.team('t0');
        final young = subject.roster.where((p) => p.age <= 24).toList()
          ..sort((a, b) => b.overall.compareTo(a.overall));
        if (young.isEmpty) break;
        final a = young.first;
        final computer = [
          for (final t in league.teams)
            if (t.id != 't0') ...t.roster.map((p) => (t.id, p))
        ]..sort((x, y) => y.$2.overall.compareTo(x.$2.overall));
        var done = false;
        for (final (club, b) in computer) {
          if (b.overall < a.overall + 5) continue;
          final (outcome, _) = _ask(league, club, a.id, b.id);
          if (outcome == 'accepted') {
            trades++;
            done = true;
            break;
          }
        }
        if (!done) break;
      }
    } else if (strategy != 'stand_pat') {
      stderr.writeln('Unknown strategy $strategy');
      exit(1);
    }

    while (league.phase == SeasonPhase.regular) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    var gf = 0, ga = 0, shots = 0, goals = 0, backups = 0;
    final subject = league.team('t0');
    final goalieIds = {
      for (final p in subject.roster)
        if (p.position == Position.g) p.id
    };
    final starter = subject.plan.goalies.first;
    for (final round in league.rounds.where((r) => r.label.startsWith('Round '))) {
      for (final f in round.games) {
        if (!f.involves('t0')) continue;
        final d = f.result!;
        final mine = f.homeId == 't0' ? d.home : d.away;
        final theirs = f.homeId == 't0' ? d.away : d.home;
        gf += mine.goals;
        ga += theirs.goals;
        if (d.startingGoalies[f.homeId == 't0' ? 0 : 1] != starter) backups++;
        for (final id in goalieIds) {
          final line = d.stats[id];
          if (line != null) {
            shots += line.shotsAgainst;
            goals += line.goalsAgainst;
          }
        }
      }
    }
    final record = league.standings().firstWhere((t) => t.id == 't0').record;
    print('$seed,${record.points},${record.wins},$gf,$ga,$shots,$goals,$backups');
    stderr.writeln('seed $seed trades $trades');
  }
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: probe <first> <last> | season <strategy> <first> <last>');
    exit(1);
  }
  if (args[0] == 'probe') {
    _probe(int.parse(args[1]), int.parse(args[2]));
  } else if (args[0] == 'season') {
    _season(args[1], int.parse(args[2]), int.parse(args[3]));
  } else {
    stderr.writeln('Unknown mode ${args[0]}');
    exit(1);
  }
}
