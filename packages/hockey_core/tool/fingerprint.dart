// Proves that a change has not altered how the game behaves, such as when code
// is tidied or moved. It plays whole leagues with every kind of manager action,
// saving and reloading along the way, and prints fingerprints of everything
// that came out. From packages/hockey_core:
//
//   dart run tool/fingerprint.dart > before.txt
//   (make the change)
//   dart run tool/fingerprint.dart > after.txt
//
// The two files must be identical. A change to the rules is meant to change
// them: this is only for changes that should not.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:hockey_core/engine.dart';

String fingerprintOf(Object? value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString().substring(0, 16);

class Run {
  Run(this.name, this.league, int seed) : random = Random(seed) {
    _listen();
    _checkpoint = jsonEncode(league.toState());
  }

  final String name;
  League league;
  final Random random;
  final results = <String, String>{};

  /// What was tried and what came of it, so a changed answer shows up too.
  final log = <String>[];
  final views = <String>[];
  final used = <String, int>{};
  final sinceCheckpoint = <String>[];
  late String _checkpoint;
  var replayDiffers = 0;

  void _listen() {
    league.onGameFinished = (season, round, f) =>
        results['$season/${f.id}'] = jsonEncode(f.result!.toJson());
  }

  League _load(String state) => League.fromState(
      jsonDecode(state) as Map<String, dynamic>,
      secret: league.secret,
      resultFor: (season, id) => MatchData.fromJson(
          jsonDecode(results['$season/$id']!) as Map<String, dynamic>));

  T pickOne<T>(List<T> list) => list[random.nextInt(list.length)];

  /// Tries one order. A refusal is part of the behaviour, so it is recorded.
  void attempt(String what, Object? Function() order) {
    try {
      var made = order();
      if (made case (final Map<String, dynamic>? command, final _)) {
        made = command;
      }
      if (made is Map<String, dynamic>) {
        sinceCheckpoint.add(jsonEncode(made));
        used[what] = (used[what] ?? 0) + 1;
        // As the server does: an order may start a round this instant.
        league.advanceTo(league.worldMs);
      }
    } on ArgumentError catch (e) {
      log.add('$what: ${e.message}');
    } on StateError catch (e) {
      log.add('$what: ${e.message}');
    }
  }

  void act(String id) {
    final club = league.team(id);
    final roster = club.roster;
    final other = pickOne([for (final t in league.teams) if (t.id != id) t]);
    switch (random.nextInt(24)) {
      case 0:
        final free = league.candidatesFor(id);
        if (free.isNotEmpty) {
          attempt('hire', () => league.hire(id, pickOne(free).id));
        }
      case 1:
        attempt('dismiss',
            () => league.dismiss(id, pickOne(StaffRole.values)));
      case 2:
        attempt(
            'upgrade', () => league.upgrade(id, pickOne(Facility.values)));
      case 3:
        final scouts = league.scoutsFor(id);
        if (scouts.isNotEmpty) {
          attempt('hireScout', () => league.hireScout(id, pickOne(scouts).id));
        }
      case 4:
        final mine = club.operations.scouts;
        if (mine.isNotEmpty) {
          attempt(
              'assignScout',
              () => league.assignScout(
                  id, pickOne(mine).id, pickOne(ScoutTask.values)));
          if (random.nextInt(5) == 0) {
            attempt('releaseScout',
                () => league.releaseScout(id, pickOne(mine).id));
          }
        }
      case 5:
        attempt('scoutNow',
            () => league.scoutNow(id, pickOne(other.roster).id));
      case 6:
        final target = pickOne(other.roster).id;
        attempt('scoutPriority', () => league.scoutPriority(id, target));
        if (random.nextBool()) {
          attempt('scoutCancel', () => league.scoutCancel(id, target));
        }
      case 7:
        attempt(
            'setNeeds',
            () => league.setNeeds(
                id, [pickOne(Role.values), pickOne(Role.values)]));
      case 8:
        final plan = club.plan.copy()..tactics.pressure = 1 + random.nextInt(5);
        attempt('plan',
            () => league.submitPlan(id, plan, lines: random.nextBool()));
      case 9:
        final plan = club.plan.copy()..tactics.physicality = 2;
        attempt('tonight',
            () => league.submitTonight(id, random.nextBool() ? plan : null));
      case 10:
        attempt(
            'letGo',
            () => league.setLetGo(
                id, pickOne(roster).id, random.nextBool()));
      case 11:
        final expiring = [for (final p in roster) if (p.contract.unsigned) p];
        if (expiring.isNotEmpty) {
          final p = pickOne(expiring);
          final salary =
              p.contract.salary + salaryStep * random.nextInt(30);
          attempt(
              'offer',
              () => league.offerContract(
                  id, p.id, ContractTerms(salary, 1 + random.nextInt(4))));
        }
      case 12:
        if (league.freeAgents.isNotEmpty) {
          final p = pickOne(league.freeAgents);
          final salary = (p.previousSalary == 0 ? minSalary : p.previousSalary) +
              salaryStep * random.nextInt(20);
          attempt(
              'bid',
              () => league.placeBid(
                  id, p.id, ContractTerms(salary, 1 + random.nextInt(3))));
          if (random.nextInt(4) == 0) {
            attempt('unbid', () => league.withdrawBid(id, p.id));
          }
        }
      case 13:
        if (random.nextInt(3) == 0) {
          final p = pickOne(roster);
          final spare = [
            for (final x in club.prospects)
              if (sameGroup(x.position, p.position)) x
          ];
          attempt(
              'cut',
              () => league.cut(id, p.id,
                  prospectId: spare.isEmpty ? null : spare.first.id));
        }
      case 14:
        if (club.prospects.isNotEmpty) {
          attempt('callUp',
              () => league.callUp(id, pickOne(club.prospects).id));
        }
      case 15:
        if (club.prospects.isNotEmpty && random.nextInt(4) == 0) {
          attempt('release',
              () => league.releaseProspect(id, pickOne(club.prospects).id));
        }
      case 16 || 17:
        // A swap of cheap players, which computer clubs sometimes accept.
        List<Player> cheap(Team t) => ([...t.roster]..sort(
                (a, b) => a.contract.salary.compareTo(b.contract.salary)))
            .take(8)
            .toList();
        final give = [pickOne(cheap(club)).id];
        final get = [
          pickOne(cheap(other)).id,
          if (random.nextInt(3) == 0) pickOne(cheap(other)).id,
        ];
        attempt(
            'trade',
            () => league.proposeTrade(id, other.id, give, get.toSet().toList(),
                cashGive: random.nextInt(3) == 0 ? 100 : 0));
      case 18:
        final offers = [
          for (final o in league.tradeOffers) if (o.toId == id) o
        ];
        if (offers.isNotEmpty) {
          attempt('answer',
              () => league.answerTrade(id, offers.first.id, random.nextBool()));
        }
      case 19:
        final mine = [
          for (final o in league.tradeOffers) if (o.fromId == id) o
        ];
        if (mine.isNotEmpty && random.nextBool()) {
          attempt('cancel', () => league.cancelTrade(id, mine.first.id));
        }
      case 20:
        if (random.nextInt(8) == 0) {
          attempt('mockDraft', () => league.startMockDraft(id));
        }
      default:
        attempt('play', () => league.play(id, league.roundKey));
    }
  }

  /// Random choices rarely hit these, so they get turns of their own.
  void actRarely(String id) {
    final expiring = league.team(id).operations.expiring;
    if (expiring.isNotEmpty && random.nextInt(3) == 0) {
      final who = pickOne([...expiring]);
      attempt('resignStaff', () => league.resignStaff(id, who));
    }
    if (league.phase == SeasonPhase.freeAgency &&
        league.freeAgents.isNotEmpty) {
      final p = pickOne(league.freeAgents.toList());
      final most = maxBid(league.team(id), league.freeAgents,
          league.bids[id] ?? const {}, p, league.config.salaryCap);
      if (most != null) {
        attempt('bid',
            () => league.placeBid(id, p.id, ContractTerms(most, 1)));
        if (random.nextInt(3) == 0) {
          attempt('unbid', () => league.withdrawBid(id, p.id));
        }
      }
    }
    if (random.nextInt(60) == 0) {
      attempt('mockDraft', () => league.startMockDraft(id));
    }
    final rivals = [for (final m in league.managed) if (m != id) m];
    if (rivals.isNotEmpty && random.nextInt(12) == 0) {
      final rival = league.team(rivals.first);
      attempt(
          'offerToManager',
          () => league.proposeTrade(id, rival.id,
              [league.team(id).roster.last.id], [rival.roster.last.id]));
      final mine = [
        for (final o in league.tradeOffers) if (o.fromId == id) o
      ];
      if (mine.isNotEmpty && random.nextBool()) {
        attempt('cancel', () => league.cancelTrade(id, mine.first.id));
      }
    }
  }

  void step() {
    for (final id in [...league.managed]) {
      act(id);
      act(id);
      actRarely(id);
    }
    final draft = league.draft;
    final clock = draft?.onClock;
    if (league.phase == SeasonPhase.draft &&
        clock != null &&
        league.managed.contains(clock) &&
        random.nextInt(3) > 0) {
      final open = league.available.toList();
      attempt('pick', () => league.pick(clock, pickOne(open).id));
    }
    const waits = [1000, 90000, 5 * minute, hour, 25 * hour];
    league.advanceTo(league.worldMs + pickOne(waits));
  }

  /// Between rounds: replaying the orders on the last save must give the same
  /// league, and the run carries on from a freshly loaded copy.
  void reload() {
    if (league.currentRound?.opened ?? false) return;
    final now = jsonEncode(league.toState());
    final replay = _load(_checkpoint);
    replay.onGameFinished = (season, round, f) {};
    for (final raw in sinceCheckpoint) {
      final c = jsonDecode(raw) as Map<String, dynamic>;
      replay.advanceTo(c['t'] as int);
      replay.applyCommand(c);
    }
    replay.advanceTo(league.worldMs);
    if (!(replay.currentRound?.opened ?? false) &&
        jsonEncode(replay.toState()) != now) {
      replayDiffers++;
    }
    final loaded = _load(now);
    if (jsonEncode(loaded.toState()) != now) log.add('reload differs');
    league = loaded;
    _listen();
    _checkpoint = now;
    sinceCheckpoint.clear();
  }

  void look() {
    for (final id in league.managed) {
      views.add(fingerprintOf(publicLeague(league, id, {id: 'someone'})));
    }
    views.add(fingerprintOf(league.builderOptions()));
    views.add(fingerprintOf([league.roundKey, league.nextStartMs]));
  }

  /// Plays until [stop] seasons have begun, reporting each time one does.
  void playUntil(int stop) {
    var seen = '';
    for (var turn = 0; turn < 6000 && league.season < stop; turn++) {
      step();
      if (turn % 7 == 0) look();
      if (turn % 11 == 0) reload();
      final now = '${league.season} ${league.phase.name}';
      if (now != seen && !(league.currentRound?.opened ?? false)) {
        seen = now;
        print('$name: season $now turn $turn '
            'state=${fingerprintOf(league.toState())}');
      }
    }
    print('$name: views=${fingerprintOf(views)} (${views.length}) '
        'refusals=${fingerprintOf(log)} (${log.length}) '
        'results=${fingerprintOf(results)} (${results.length}) '
        'replaysDiffering=$replayDiffers');
    final kinds = used.keys.toList()..sort();
    print('$name: orders ${[for (final k in kinds) '$k=${used[k]}'].join(' ')}');
  }
}

void main() {
  final season = League.create(secret: 'fingerprint-season')
    ..claim('t0')
    ..claim('t5');
  Run('season world', season, 11).playUntil(3);

  final fresh = League.create(
      secret: 'fingerprint-new', openClubs: true, startingDraft: true);
  fresh.claimBuilt('Aurora Bay', 'Royals');
  fresh.claimBuilt('Red Mesa', 'Hawks');
  Run('new world', fresh, 23).playUntil(2);
}
