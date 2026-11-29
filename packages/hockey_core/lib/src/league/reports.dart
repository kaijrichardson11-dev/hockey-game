/// Writes game reviews and the weekly newsletter. Server only, though
/// everything it says comes from what happened in public.
library;

import '../models/player.dart';
import '../models/review.dart';
import '../models/team.dart';
import '../rules.dart' show sameGroup;
import '../sim/match.dart';

const _rookieAge = 21;
const _veteranAge = 34;

String _percent(num part, num whole) =>
    '${(part * 100 / whole).round()}%';

String _count(int n, String thing) => '$n $thing${n == 1 ? '' : 's'}';

/// "Ann", "Ann and Bo", or "Ann, Bo, Cy and 2 more". [ps] is never empty.
String _listed(List<Player> ps) {
  final names = [for (final p in ps.take(3)) p.name];
  if (ps.length > 3) return '${names.join(', ')} and ${ps.length - 3} more';
  if (names.length == 1) return names.first;
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// Looks over [side]'s game and picks out what matters. [before] is each
/// player's condition going in. [earlier] is each player's season statistics
/// before this game. The condition on [team]'s players is already afterwards.
GameReview reviewGame({
  required MatchSim sim,
  required MatchSide side,
  required Team team,
  required String title,
  required Map<String, double> before,
  required Map<String, StatLine> earlier,
  required double recovery,
}) {
  final other = sim.other(side);
  final won = side.goals > other.goals;
  final margin = (side.goals - other.goals).abs();
  final extra = sim.wentToShootout
      ? ' in a shootout'
      : sim.wentToOvertime
          ? ' in overtime'
          : '';
  final headline = '${won ? 'Won' : 'Lost'} ${side.goals}-${other.goals}$extra '
      '${won && margin >= 3 ? 'going away ' : !won && margin >= 3 ? 'badly ' : ''}'
      'against the ${other.team.name}.';

  // Each point carries a weight, so only the loudest few are told.
  final good = <(double, String)>[];
  final improve = <(double, String)>[];
  void well(double weight, String text) => good.add((weight, text));
  void poorly(double weight, String text) => improve.add((weight, text));

  final lines = [
    for (final p in team.roster)
      if (sim.stats[p.id] != null) (p, sim.stats[p.id]!)
  ];
  int total(int Function(StatLine) of) =>
      lines.fold(0, (s, e) => s + of(e.$2));

  // The penalty takers, the most penalized first.
  final sinner = [
    for (final (p, s) in lines)
      if (s.pim > 0) (p, s)
  ]..sort((a, b) => b.$2.pim.compareTo(a.$2.pim));

  // What decided the game, in goals: special teams, the goalie, and everything
  // else at even strength. Together the three make up the margin.
  final ppNet = side.ppGoals - other.ppGoals;
  final goalies = [
    for (final (p, s) in lines)
      if (p.position == Position.g && s.shotsAgainst >= 10) (p, s)
  ]..sort((a, b) => b.$2.shotsAgainst.compareTo(a.$2.shotsAgainst));
  final goalie = goalies.firstOrNull;
  // A typical goalie stops about .905 of the shots against him.
  final goalieNet = goalie == null
      ? 0.0
      : goalie.$2.shotsAgainst * (1 - .905) - goalie.$2.goalsAgainst;
  final evenNet = (side.goals - other.goals) - ppNet - goalieNet;
  final biggest = [
    ('special', ppNet.toDouble()),
    ('goalie', goalieNet),
    ('even', evenNet),
  ]..sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));
  final String decisive;
  if (biggest.first.$2.abs() < 1) {
    decisive = 'No one factor decided it: the margin came from all over the '
        'game.';
  } else if (biggest.first.$1 == 'special') {
    decisive = ppNet > 0
        ? 'The power play decided it: ${_count(side.ppGoals, 'goal')}, and '
            'the penalty kill let in ${other.ppGoals}.'
        : 'The penalty kill decided it: ${_count(other.ppGoals, 'goal')} got '
            'past it, and the power play scored ${side.ppGoals}.';
  } else if (biggest.first.$1 == 'goalie') {
    final g = goalie!;
    final sv = g.$2.savePct.toStringAsFixed(3);
    final shots = _count(g.$2.shotsAgainst, 'shot');
    decisive = goalieNet > 0
        ? '${g.$1.name} decided it: ${g.$2.saves} of $shots stopped ($sv), '
            'about ${_count(goalieNet.round(), 'goal')} better than usual.'
        : '${g.$1.name} decided it: ${g.$2.saves} of $shots stopped ($sv), '
            'about ${_count((-goalieNet).round(), 'goal')} worse than usual.';
  } else {
    decisive = evenNet > 0
        ? 'Even strength decided it: your lines were '
            '${_count(evenNet.round(), 'goal')} ahead at full strength.'
        : 'Even strength decided it: your lines were '
            '${_count((-evenNet).round(), 'goal')} behind at full strength.';
  }

  final shotGap = side.shotsOnGoal - other.shotsOnGoal;
  if (shotGap >= 6) {
    well(shotGap / 4,
        'You outshot them ${side.shotsOnGoal} to ${other.shotsOnGoal}.');
  } else if (shotGap <= -6) {
    poorly(-shotGap / 4,
        'They outshot you ${other.shotsOnGoal} to ${side.shotsOnGoal}.');
  }

  if (side.ppGoals > 0) {
    well(1.5 + side.ppGoals,
        'The power play scored ${_count(side.ppGoals, 'time')} in '
        '${_count(side.ppChances, 'chance')}.');
  } else if (side.ppChances >= 3) {
    poorly(side.ppChances * .7,
        'The power play went 0 for ${side.ppChances}.');
  }
  if (other.ppGoals >= 2) {
    poorly(1.5 + other.ppGoals,
        'The penalty kill gave up ${other.ppGoals} goals.');
  } else if (other.ppGoals == 0 && other.ppChances >= 3) {
    well(other.ppChances * .8,
        'The penalty kill stopped all ${other.ppChances} of their chances.');
  }

  final minutes = total((s) => s.pim);
  final sinnerNote = sinner.isEmpty
      ? ''
      : ' ${sinner.first.$1.name} took ${_count(sinner.first.$2.pim, 'minute')}.';
  if (minutes >= 12) {
    poorly(minutes / 5, 'Too many penalties: $minutes minutes.$sinnerNote');
  } else if (minutes <= 2) {
    well(1.2, 'A disciplined night with hardly a penalty.');
  }

  final taken = total((s) => s.faceoffsTaken);
  if (taken >= 20) {
    final won_ = total((s) => s.faceoffsWon);
    if (won_ >= taken * .56) {
      well(1.4, 'Your centres won ${_percent(won_, taken)} of faceoffs.');
    } else if (won_ <= taken * .44) {
      // Name the centre who lost the most draws.
      final centres = [
        for (final (p, s) in lines)
          if (p.position == Position.c && s.faceoffsTaken >= 5) (p, s)
      ]..sort((a, b) => (a.$2.faceoffsWon / a.$2.faceoffsTaken)
          .compareTo(b.$2.faceoffsWon / b.$2.faceoffsTaken));
      final centre = centres.firstOrNull;
      poorly(
          1.4,
          'You won only ${_percent(won_, taken)} of faceoffs.'
          '${centre == null ? '' : ' ${centre.$1.name} won ${centre.$2.faceoffsWon} of ${centre.$2.faceoffsTaken}.'}');
    }
  }

  // How each forward line did while it was out there.
  final dressed = side.lineup.plan;
  final byLine = [
    for (var i = 0; i < dressed.forwardLines.length; i++)
      (
        i,
        dressed.forwardLines[i]
            .fold(0, (s, id) => s + (sim.stats[id]?.plusMinus ?? 0))
      )
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  if (byLine.first.$2 >= 3) {
    well(byLine.first.$2 * .8,
        'Line ${byLine.first.$1 + 1} won its shifts (combined +/- '
        '+${byLine.first.$2}).');
  }
  if (byLine.last.$2 <= -3) {
    poorly(-byLine.last.$2 * .8,
        'Line ${byLine.last.$1 + 1} was outscored (combined +/- '
        '${byLine.last.$2}).');
  }

  // What to do about a goalie who had a bad night: start a better one, or cut
  // the shots against him.
  String goalieAdvice(Player starter) {
    final backups = [
      for (final p in team.roster)
        if (p.position == Position.g && p.id != starter.id) p
    ]..sort((a, b) => b.overall.compareTo(a.overall));
    if (backups.isEmpty) return '';
    final backup = backups.first;
    return backup.overall > starter.overall
        ? 'Start ${backup.name} next game: rated ${backup.overall}, against '
            '${starter.name} at ${starter.overall}.'
        : 'No other goalie is rated higher than ${starter.name}, so keep '
            'shots down in front of him.';
  }

  final stories = <(double, String)>[];
  for (final (p, s) in lines) {
    if (p.position == Position.g) {
      if (s.shotsAgainst < 10) continue;
      if (s.savePct >= .925) {
        well(2 + (s.savePct - .925) * 60,
            '${p.name} stopped ${s.saves} of ${s.shotsAgainst} shots.');
      } else if (s.savePct < .87) {
        poorly(2 + (.87 - s.savePct) * 60,
            'Goaltending: ${p.name} stopped ${s.saves} of '
            '${s.shotsAgainst}. ${goalieAdvice(p)}');
      }
      if (s.goalsAgainst == 0) {
        stories.add((6, '${p.name} posted a shutout.'));
      }
      final past = earlier[p.id];
      if (past != null &&
          past.gp >= 4 &&
          past.savePct < .895 &&
          s.savePct >= .93) {
        stories.add((
          5,
          'Turning it around? ${p.name}, at '
              '${past.savePct.toStringAsFixed(3)} coming in, stopped '
              '${_percent(s.saves, s.shotsAgainst)}.'
        ));
      }
      continue;
    }
    final scored = [
      if (s.goals > 0) _count(s.goals, 'goal'),
      if (s.assists > 0) _count(s.assists, 'assist'),
    ].join(' and ');

    if (s.goals >= 3) {
      stories.add((7, 'Hat trick for ${p.name}.'));
    } else if (p.age <= _rookieAge && s.points >= 2) {
      stories.add((
        4.0 + s.points,
        'Young star: ${p.name}, ${p.age}, had $scored.'
      ));
    } else if (p.age >= _veteranAge && s.points >= 2) {
      stories.add((
        4.0 + s.points,
        'Still got it: ${p.name}, ${p.age}, had $scored.'
      ));
    } else if (s.points >= 3) {
      stories.add((3.0 + s.points, '${p.name} led the way with $scored.'));
    }
    final past = earlier[p.id];
    if (s.goals > 0 && past != null && past.gp >= 8 && past.goals == 0) {
      stories.add((5, 'At last: ${p.name} scored for the first time this season.'));
    }
  }

  final tiredStarters = [
    for (final (p, _) in lines)
      if (p.position != Position.g && (before[p.id] ?? 100) < tiredBelow) p
  ];
  if (tiredStarters.length >= 2) {
    poorly(tiredStarters.length * .8,
        '${_listed(tiredStarters)} started tired. Rest them, or roll your '
        'lines more evenly.');
  }

  // How each line did, and who stood out.
  final lineNotes = <String>[];
  final lineTotals = <({int line, int goals, int points, int shots, int plus})>[];
  for (var i = 0; i < dressed.forwardLines.length; i++) {
    var goals = 0, points = 0, shots = 0, plus = 0;
    for (final id in dressed.forwardLines[i]) {
      final s = sim.stats[id];
      if (s == null) continue;
      goals += s.goals;
      points += s.points;
      shots += s.shots;
      plus += s.plusMinus;
    }
    lineTotals.add(
        (line: i + 1, goals: goals, points: points, shots: shots, plus: plus));
    lineNotes.add('Line ${i + 1}: ${_count(goals, 'goal')}, '
        '${_count(shots, 'shot')}, combined +/- ${plus > 0 ? '+' : ''}$plus');
  }
  for (var i = 0; i < dressed.defensePairs.length; i++) {
    var points = 0, blocks = 0, plus = 0;
    for (final id in dressed.defensePairs[i]) {
      final s = sim.stats[id];
      if (s == null) continue;
      points += s.points;
      blocks += s.blocks;
      plus += s.plusMinus;
    }
    lineNotes.add('Pair ${i + 1}: ${_count(points, 'point')}, '
        '${_count(blocks, 'block')}, combined +/- ${plus > 0 ? '+' : ''}$plus');
  }

  double rating(StatLine s) =>
      s.goals * 3 + s.assists * 2 + s.shots * .3 + s.plusMinus * .8 +
      s.hits * .15 + s.blocks * .4;
  final skaters = [
    for (final e in lines)
      if (e.$1.position != Position.g) e
  ]..sort((a, b) {
      final d = rating(b.$2).compareTo(rating(a.$2));
      return d != 0 ? d : a.$1.id.compareTo(b.$1.id);
    });
  final best = <String>[
    for (final (p, s) in skaters.take(3))
      '${p.name}: ${_count(s.goals, 'goal')}, ${_count(s.assists, 'assist')}, '
          '${_count(s.shots, 'shot')}, ${s.plusMinus > 0 ? '+' : ''}'
          '${s.plusMinus}'
  ];

  // These smaller points fill in when nothing louder happened: all are true of
  // this game, and each is weighted below the real problems, the worst first.
  void also(double weight, String text) =>
      improve.add((weight.clamp(0.0, .99), text));
  final goalShare =
      side.shotsOnGoal == 0 ? 0.0 : side.goals / side.shotsOnGoal;
  if (goalShare < .12) {
    final cold = [
      for (final (p, s) in lines)
        if (p.position != Position.g && s.shots >= 3 && s.goals == 0) (p, s)
    ]..sort((a, b) => b.$2.shots.compareTo(a.$2.shots));
    also(
        .5 + (.12 - goalShare) * 4,
        cold.isEmpty
            ? 'Finishing: ${_count(side.goals, 'goal')} from '
                '${_count(side.shotsOnGoal, 'shot')}. Sharpshooters beside a '
                'Playmaker help.'
            : '${cold.first.$1.name} had ${_count(cold.first.$2.shots, 'shot')} '
                'and no goal. Try him on a line with a Playmaker.');
  }
  if (shotGap > -6 && other.shotsOnGoal >= 22) {
    also(
        .3 + (other.shotsOnGoal - 22) * .02,
        'You allowed ${other.shotsOnGoal} shots. Less offensive pressure '
        'gives up fewer.');
  }
  if (minutes > 2 && minutes < 12) {
    also(
        minutes * .06,
        'Penalties cost you $minutes minutes.$sinnerNote Calmer play means '
        'fewer.');
  }
  if (side.ppGoals == 0 && side.ppChances > 0 && side.ppChances < 3) {
    also(
        .55,
        'The power play did not score in '
        '${_count(side.ppChances, 'chance')}.'
        '${skaters.isEmpty ? '' : ' Put ${skaters.first.$1.name}, your best '
            'skater tonight, on the first unit.'}');
  }
  if (other.ppGoals == 1) {
    final blockers = [
      for (final (p, s) in lines)
        if (p.position != Position.g && s.blocks > 0) (p, s)
    ]..sort((a, b) => b.$2.blocks.compareTo(a.$2.blocks));
    also(
        .6,
        blockers.isEmpty
            ? 'The penalty kill gave up a goal. Check who is killing penalties.'
            : 'The penalty kill gave up a goal. Keep ${blockers.first.$1.name} '
                'on it: he had ${_count(blockers.first.$2.blocks, 'block')}.');
  }
  if (taken >= 10) {
    final share = total((s) => s.faceoffsWon) / taken;
    if (share > .44 && share < .5) {
      also(.35,
          'Faceoffs: you won ${_percent(share, 1)}, losing more than you won.');
    }
  }
  final quiet = [...lineTotals]..sort((a, b) {
      final d = (a.points * 4 + a.shots + a.plus)
          .compareTo(b.points * 4 + b.shots + b.plus);
      return d != 0 ? d : a.line - b.line;
    });
  final quietLine = dressed.forwardLines[quiet.first.line - 1];
  final quietest = [
    for (final id in quietLine)
      if (sim.stats[id] != null && team.maybePlayer(id) != null)
        (team.player(id), sim.stats[id]!)
  ]..sort((a, b) => a.$2.shots.compareTo(b.$2.shots));
  final spare = [
    for (final p in team.roster)
      if (p.position.isForward &&
          sim.stats[p.id] == null &&
          p.returnRound <= sim.round &&
          p.condition >= tiredBelow)
        p
  ]..sort((a, b) => b.overall.compareTo(a.overall));
  if (quietest.isNotEmpty) {
    final weak = quietest.first;
    also(
        .4,
        spare.isEmpty
            ? '${weak.$1.name} had ${_count(weak.$2.shots, 'shot')} on line '
                '${quiet.first.line}. Try a different mix of roles.'
            : '${weak.$1.name} had ${_count(weak.$2.shots, 'shot')} on line '
                '${quiet.first.line}. ${spare.first.name} (overall '
                '${spare.first.overall}) sat out; try him there.');
  }
  final worst = skaters.isEmpty ? null : skaters.last;
  if (worst != null && worst.$2.plusMinus < 0) {
    also(.38,
        '${worst.$1.name} struggled, finishing ${worst.$2.plusMinus}.');
  }
  final worn = [
    for (final (p, _) in lines)
      if (p.position != Position.g && p.condition < tiredBelow) p
  ];
  if (worn.isNotEmpty) {
    also(
        .25 + worn.length * .03,
        '${_listed(worn)} finished below $tiredBelow% condition. Rest them '
        'next game.');
  }
  final defenseShots = [
    for (final (p, s) in lines)
      if (p.position == Position.d) s.shots
  ].fold(0, (a, b) => a + b);
  also(
      .1,
      'Your defense added ${_count(defenseShots, 'shot')}. An Offensive '
      'Defenseman adds more from the point.');
  // The unit (a forward line or a defense pair) with the worst combined +/-.
  // Its weakest member goes out for a healthy bench player in the same group
  // who rates higher: the named swap that would help most.
  int plusOf(List<String> ids) =>
      ids.fold(0, (s, id) => s + (sim.stats[id]?.plusMinus ?? 0));
  final units = [
    for (var i = 0; i < dressed.forwardLines.length; i++)
      ('Line ${i + 1}', dressed.forwardLines[i]),
    for (var i = 0; i < dressed.defensePairs.length; i++)
      ('Pair ${i + 1}', dressed.defensePairs[i]),
  ]..sort((a, b) => plusOf(a.$2).compareTo(plusOf(b.$2)));
  final unit = units.first;
  final members = [
    for (final id in unit.$2)
      if (sim.stats[id] != null && team.maybePlayer(id) != null)
        team.player(id)
  ]..sort((a, b) =>
      sim.stats[a.id]!.plusMinus.compareTo(sim.stats[b.id]!.plusMinus));
  final slumper = members.firstOrNull;
  final benchers = slumper == null
      ? const <Player>[]
      : [
          for (final p in team.roster)
            if (p.position != Position.g &&
                sim.stats[p.id] == null &&
                p.returnRound <= sim.round &&
                p.condition >= tiredBelow &&
                sameGroup(p.position, slumper.position) &&
                p.overall > slumper.overall)
              p
        ]..sort((a, b) => b.overall.compareTo(a.overall));
  final bench = benchers.firstOrNull;
  final unitPlus = plusOf(unit.$2);
  String signed(int n) => n > 0 ? '+$n' : '$n';
  also(
      bench != null && slumper != null && unitPlus <= -2 ? 7.0 : .05,
      bench == null || slumper == null
          ? 'Compare your line ratings: a better mix of roles helps every shift.'
          : '${unit.$1} was ${signed(unitPlus)}. Swap ${bench.name} (overall '
              '${bench.overall}) in for ${slumper.name} (overall '
              '${slumper.overall}, ${signed(sim.stats[slumper.id]!.plusMinus)}).');

  final sitting = <String>[
    for (final e in side.lineup.replacements.entries)
      if (team.maybePlayer(e.key) case final out?)
        if (team.maybePlayer(e.value) case final back?)
          '${out.name} ${out.returnRound > sim.round && !sim.injuries.containsKey(out.id) ? 'was hurt' : sim.injuries.containsKey(out.id) ? 'was injured in the game' : 'was too tired'}, '
              'so ${back.name} played.'
  ];

  final fatigue = [
    for (final (p, _) in lines)
      Fatigue(p.id, p.shortName, (before[p.id] ?? 100).round(),
          p.condition.round())
  ]..sort((a, b) => a.after != b.after
      ? a.after - b.after
      : a.playerId.compareTo(b.playerId));

  // What sitting out was worth. Someone who had played would have lost about
  // what the others in their position did tonight.
  int typicalLoss(Position position) {
    final losses = [
      for (final (p, _) in lines)
        if (sameGroup(p.position, position))
          (before[p.id] ?? 100) - p.condition
    ];
    if (losses.isEmpty) return 0;
    return (losses.reduce((a, b) => a + b) / losses.length).round();
  }

  final rested = [
    for (final p in team.roster)
      if (sim.stats[p.id] == null && p.returnRound <= sim.round)
        Rested(
            p.id,
            p.shortName,
            p.condition.round(),
            (p.condition + recovery).clamp(0, 100).round(),
            typicalLoss(p.position))
  ]..sort((a, b) {
      final d = a.condition - b.condition;
      return d != 0 ? d : a.playerId.compareTo(b.playerId);
    });

  List<String> top(List<(double, String)> list) {
    list.sort((a, b) {
      final d = b.$1.compareTo(a.$1);
      return d != 0 ? d : a.$2.compareTo(b.$2);
    });
    return [for (final e in list.take(3)) e.$2];
  }

  return GameReview(
    fixtureId: sim.id,
    title: title,
    headline: headline,
    decisive: decisive,
    good: top(good),
    improve: top(improve),
    stories: top(stories),
    lineNotes: lineNotes,
    best: best,
    rested: rested,
    sitting: sitting,
    fatigue: fatigue,
  );
}

/// Season totals as they stood at the last newsletter, so that the next can
/// say what has happened since.
class WeekMark {
  const WeekMark(
      this.gp, this.goals, this.points, this.shotsAgainst, this.saves);
  final int gp;
  final int goals;
  final int points;
  final int shotsAgainst;
  final int saves;

  static WeekMark of(StatLine s) =>
      WeekMark(s.gp, s.goals, s.points, s.shotsAgainst, s.saves);

  List<int> toJson() => [gp, goals, points, shotsAgainst, saves];

  static WeekMark fromJson(Object? json) {
    final v = (json as List).cast<int>();
    return WeekMark(v[0], v[1], v[2], v[3], v[4]);
  }
}

const _blank = WeekMark(0, 0, 0, 0, 0);

/// Three to five stories from around the league since the last issue.
/// [teamMarks] is each club's points back then, and [prospects] the juniors
/// with their clubs.
List<String> newsletter({
  required List<Team> teams,
  required Map<String, WeekMark> marks,
  required Map<String, int> teamMarks,
  required List<(Player, String)> prospects,
}) {
  // Each story has a kind, so that one issue is not all about one thing.
  final stories = <(double, String, String)>[];
  void story(double weight, String kind, String text) =>
      stories.add((weight, kind, text));

  final players = [
    for (final t in teams)
      for (final p in t.roster) (p, t)
  ];
  WeekMark week(Player p) {
    final then = marks[p.id] ?? _blank;
    final now = p.season;
    return WeekMark(now.gp - then.gp, now.goals - then.goals,
        now.points - then.points, now.shotsAgainst - then.shotsAgainst,
        now.saves - then.saves);
  }

  /// The skater passing [test] with the most points since the last issue.
  (Player, Team)? hottest(bool Function(Player) test, int atLeast) {
    (Player, Team)? best;
    for (final e in players) {
      if (e.$1.position == Position.g || !test(e.$1)) continue;
      final points = week(e.$1).points;
      if (points < atLeast) continue;
      if (best == null ||
          points > week(best.$1).points ||
          (points == week(best.$1).points &&
              e.$1.id.compareTo(best.$1.id) < 0)) {
        best = e;
      }
    }
    return best;
  }

  final rookie = hottest((p) => p.age <= _rookieAge, 3);
  if (rookie != null) {
    final (p, t) = rookie;
    story(6.0 + week(p).points * .3, 'rookie',
        'Rookie watch: ${p.name}, ${p.age}, of the ${t.name} put up '
        '${_count(week(p).points, 'point')} this week.');
  }
  final veteran = hottest((p) => p.age >= _veteranAge, 3);
  if (veteran != null) {
    final (p, t) = veteran;
    story(6.2 + week(p).points * .3, 'veteran',
        'Turning back the clock: ${p.name}, ${p.age}, had '
        '${_count(week(p).points, 'point')} for the ${t.name}.');
  }
  final hot = hottest((p) => true, 5);
  if (hot != null && hot.$1 != rookie?.$1 && hot.$1 != veteran?.$1) {
    final (p, t) = hot;
    story(4.0 + week(p).points * .3, 'hot',
        'Hot hand: ${p.name} (${t.name}) had ${_count(week(p).points, 'point')}, '
        'including ${_count(week(p).goals, 'goal')}.');
  }

  for (final (p, t) in players) {
    if (p.position != Position.g) continue;
    final then = marks[p.id] ?? _blank;
    final since = week(p);
    if (then.shotsAgainst < 60 || since.shotsAgainst < 40) continue;
    final old = then.saves / then.shotsAgainst;
    final fresh = since.saves / since.shotsAgainst;
    if (old < .895 && fresh >= .915) {
      story(7 + (fresh - old) * 40, 'goalie',
          'Turnaround in goal: ${p.name} of the ${t.name} was at '
          '${old.toStringAsFixed(3)} and has stopped at '
          '${fresh.toStringAsFixed(3)} this week.');
    }
  }

  var streak = 0;
  Team? streaking;
  var slump = 1 << 20;
  Team? slumping;
  var most = 0;
  for (final t in teams) {
    final gained = t.record.points - (teamMarks[t.id] ?? 0);
    if (gained > most) most = gained;
    if (gained > streak) {
      streak = gained;
      streaking = t;
    }
    if (gained < slump) {
      slump = gained;
      slumping = t;
    }
  }
  if (streaking != null && streak >= 7) {
    story(5 + streak * .2, 'team',
        'The ${streaking.name} took $streak points this week, the best in '
        'the league.');
  }
  if (slumping != null && slump <= 2 && most >= 6) {
    story(3.5, 'slump',
        'Rough week for the ${slumping.name}: '
        '${_count(slump, 'point')}.');
  }


  final juniors = [
    for (final e in prospects)
      if (e.$1.position != Position.g && e.$1.season.gp > 0) e
  ]..sort((a, b) => a.$1.season.points != b.$1.season.points
      ? b.$1.season.points - a.$1.season.points
      : a.$1.id.compareTo(b.$1.id));
  if (juniors.isNotEmpty) {
    final (p, club) = juniors.first;
    story(3.2, 'junior',
        'Junior report: ${p.name} leads the prospects with '
        '${_count(p.season.points, 'point')} for $club.');
  }

  // The scoring race is always there to fill a quiet week.
  final leaders = [
    for (final e in players)
      if (e.$1.position != Position.g && e.$1.season.gp > 0) e
  ]..sort((a, b) => a.$1.season.points != b.$1.season.points
      ? b.$1.season.points - a.$1.season.points
      : a.$1.id.compareTo(b.$1.id));
  if (leaders.isNotEmpty) {
    final (p, t) = leaders.first;
    story(3, 'leader',
        'Scoring race: ${p.name} (${t.name}) leads with '
        '${_count(p.season.points, 'point')}.');
  }
  final table = [...teams]
    ..sort((a, b) => a.record.points != b.record.points
        ? b.record.points - a.record.points
        : a.id.compareTo(b.id));
  story(1, 'table',
      'Top of the table: the ${table.first.name} with '
      '${table.first.record.points} points.');

  stories.sort((a, b) {
    final d = b.$1.compareTo(a.$1);
    return d != 0 ? d : a.$3.compareTo(b.$3);
  });
  // One of each kind first. A second helping only fills a thin week.
  final used = <String>{};
  final chosen = [
    for (final s in stories)
      if (used.add(s.$2)) s.$3
  ].take(5).toList();
  for (final s in stories) {
    if (chosen.length >= 3) break;
    if (!chosen.contains(s.$3)) chosen.add(s.$3);
  }
  return chosen;
}
