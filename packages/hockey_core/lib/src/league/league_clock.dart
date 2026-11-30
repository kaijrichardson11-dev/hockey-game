part of 'league.dart';

/// Time passing and games being played.
///
/// [advanceTo] is the heart of the league. The server calls it every second, and it
/// does whatever has come due, saving after each round or step. Managed clubs'
/// games are played one at a time. [_applyResult] records everything a finished
/// game changes.
extension LeagueClock on League {
  void advanceTo(int ms) {
    if (ms < worldMs) return;
    while (true) {
      if (phase == SeasonPhase.draft) {
        if (!_runDraft(ms)) break;
        revision++;
        onCheckpoint?.call();
        continue;
      }
      if (phase.betweenSeasons) {
        if (ms < _nextSeasonStart) break;
        // Orders are stamped with worldMs, so it must keep up with events.
        worldMs = math.max(worldMs, _nextSeasonStart);
        if (phase == SeasonPhase.offseason) {
          _openFreeAgency();
        } else if (phase == SeasonPhase.freeAgency) {
          _closeFreeAgency();
          _afterBidding();
        } else {
          _startNextSeason();
        }
        revision++;
        onCheckpoint?.call();
        continue;
      }
      final round = rounds[currentRoundIndex];
      if (!round.opened) {
        if (ms < round.startMs) break;
        _openRound(round);
        revision++;
      }
      final closedAt = _playLiveGames(round, ms);
      if (closedAt == null) break;
      // Games with no manager are not staged: their results arrive together.
      for (final f in round.games) {
        if (f.applied) continue;
        _startGame(round, f, closedAt);
        f.sim!.runToEnd();
        _finishGame(round, f, closedAt);
      }
      worldMs = math.max(worldMs, closedAt);
      _closeRound(round, closedAt);
      revision++;
      onCheckpoint?.call();
    }
    worldMs = ms;
  }

  /// Plays the managed clubs' games one after another, so only one is ever in
  /// progress. Returns when the last one ended, or null if they are not done
  /// by [ms].
  int? _playLiveGames(Round round, int ms) {
    var at = round.startMs;
    for (final f in round.live) {
      if (f.result != null) {
        at = f.startMs! + _worldMsFor(f.result!.elapsed);
        continue;
      }
      if (f.sim == null) {
        if (ms < at) return null;
        _startGame(round, f, at);
        revision++;
      }
      final sim = f.sim!;
      sim.runUntil(_engineSeconds(ms - f.startMs!));
      final end = f.startMs! + _worldMsFor(sim.elapsed);
      if (!sim.finished || ms < end) return null;
      _finishGame(round, f, end);
      at = end;
    }
    return ms < at ? null : at;
  }

  void _finishGame(Round round, Fixture f, int endMs) {
    _applyResult(f, round, endMs);
    revision++;
    onGameFinished?.call(season, round, f);
  }

  /// How far into a game the engine should be after [worldMs] of world time.
  int _engineSeconds(int worldMs) =>
      worldMs * periodSeconds ~/ (config.periodRealSeconds * 1000);

  int _worldMsFor(int engineSeconds) =>
      (engineSeconds * config.periodRealSeconds * 1000 / periodSeconds).ceil();

  void _openRound(Round round) {
    round.opened = true;
    if (openClubs) _nameBots();
    if (round.index > 0) {
      for (final t in teams) {
        for (final p in t.roster) {
          p.condition = math.min(
              100, p.condition + recoveryPerGame + t.operations.recoveryBonus);
          if (p.injury != null && p.returnRound <= round.index) {
            p.injury = null;
            if (managed.contains(t.id)) {
              _post(round.startMs, '${p.name} is fit to play again.', t.id);
            }
          }
        }
      }
    }
    // A manager who has not put lines together gets the assistant coach's
    // latest picks, which improve as the scouts learn.
    for (final t in teams) {
      if (managed.contains(t.id) && !t.linesChosen) _assistantLines(t);
    }
    ready.clear();
    // Fixed now, so that a club claimed mid-round cannot start a second game
    // alongside one in progress.
    round.live = [
      for (final f in round.games)
        if (managed.contains(f.homeId) || managed.contains(f.awayId)) f
    ];
  }

  /// Faceoff. This is when each club's saved plan is locked in.
  void _startGame(Round round, Fixture f, int atMs) {
    bool rotate(Team t) {
      final saved = t.playingPlan;
      final limit = saved.automation.rotateGoalieAfter;
      final starter = t.player(saved.goalies[0]);
      if (limit > 0 && starter.consecutiveStarts >= limit) return true;
      // A worn-out starter sits, as tired skaters do, if the backup is
      // fresher and fit.
      final rest = saved.automation.restBelowCondition;
      final backup = t.player(saved.goalies[1]);
      return rest > 0 &&
          starter.condition < goalieRestBelow &&
          backup.condition > starter.condition &&
          backup.returnRound <= round.index;
    }

    final home = team(f.homeId);
    final away = team(f.awayId);
    f.startMs = atMs;
    f.sim = MatchSim(
      id: f.id,
      home: home,
      away: away,
      vault: _vault,
      rng: Rng.keyed(secret, 'game:${f.id}'),
      round: round.index,
      isPlayoff: f.series != null,
      homeSwapGoalies: rotate(home),
      awaySwapGoalies: rotate(away),
      periodRealSeconds: config.periodRealSeconds,
      wear: {
        ...wearFactors(secret, f.id, home.id, home.roster),
        ...wearFactors(secret, f.id, away.id, away.roster),
      },
    );
  }

  void _applyResult(Fixture f, Round round, int endMs) {
    final sim = f.sim!;
    for (final side in [sim.home, sim.away]) {
      final t = side.team;
      final opponent = sim.other(side);
      final won = side.goals > opponent.goals;
      // What a review will compare against.
      final reviewed = managed.contains(t.id);
      final conditions = {
        if (reviewed)
          for (final p in t.roster) p.id: p.condition
      };
      final totals = {
        if (reviewed)
          for (final p in t.roster)
            p.id: statsFromJson(statsToJson(p.season))
      };
      if (f.series == null) {
        final r = t.record;
        if (won) {
          r.wins++;
        } else if (sim.wentToOvertime) {
          r.otLosses++;
        } else {
          r.losses++;
        }
        r.goalsFor += side.goals;
        r.goalsAgainst += opponent.goals;
        r.ppGoals += side.ppGoals;
        r.ppChances += side.ppChances;
      }
      final gameWear = wearFactors(secret, f.id, t.id, t.roster);
      final starter = sim.startingGoalies[identical(side, sim.home) ? 0 : 1];
      for (final p in t.roster) {
        final line = sim.stats[p.id];
        if (f.series == null && p.returnRound <= round.index) {
          p.healthyGames++;
          if (line != null) p.dressedGames++;
        }
        if (line != null) {
          (f.series == null ? p.season : p.playoffs).add(line);
          if (p.position == Position.g) {
            p.condition = math.max(
                0, p.condition - line.toiSeconds / 3600 * goalieWear);
          } else {
            // Some skaters tire faster or slower on a given night.
            final wear = (p.role == Role.ironManD ? ironManTiring : 1.0) *
                (gameWear[p.id] ?? 1.0);
            p.condition = math.max(
                0, p.condition - line.toiSeconds / 60 * .78 * wear);
          }
        }
        if (p.position == Position.g) {
          p.consecutiveStarts = p.id == starter ? p.consecutiveStarts + 1 : 0;
        }
        final out = sim.injuries[p.id];
        if (out != null) {
          p.returnRound = round.index + 1 + out;
          p.injury = 'Injured';
          if (managed.contains(t.id)) {
            _post(
                endMs,
                '${p.name} is injured and will miss $out game${out == 1 ? '' : 's'}.',
                t.id,
                'lines');
          }
        }
      }
      if (reviewed) {
        final review = reviewGame(
          sim: sim,
          side: side,
          team: t,
          title: round.label,
          before: conditions,
          earlier: totals,
          recovery: recoveryPerGame + t.operations.recoveryBonus,
        );
        final mine = reviews[t.id] ??= [];
        mine.insert(0, review);
        if (mine.length > 12) mine.removeLast();
        _post(endMs, '${review.headline} Read the review.', t.id,
            'game:${f.id}');
        if (side.lineup.replacements.isNotEmpty) {
          _post(
              endMs,
              'Players had to sit out: ${review.sitting.join(' ')}',
              t.id,
              'lines');
        }
      }
      // Lines set for this game only give way to the usual ones.
      t.tonight = null;
    }

    final s = f.series;
    if (s != null) {
      final winnerId = sim.home.goals > sim.away.goals ? f.homeId : f.awayId;
      winnerId == s.highId ? s.highWins++ : s.lowWins++;
    }
    // Full play-by-play is kept for games a person had a stake in.
    final watched = managed.contains(f.homeId) || managed.contains(f.awayId);
    f.result = sim.snapshot(keyEventsOnly: !watched);
    f.sim = null;
  }
}
