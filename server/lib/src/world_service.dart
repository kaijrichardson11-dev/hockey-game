import 'dart:convert';
import 'dart:math' as math;
import 'dart:math' show Random;

import 'package:hockey_core/engine.dart';

import 'database.dart';
import 'passwords.dart';

/// Longest server downtime that is simulated on restart.
const _maxCatchUp = Duration(days: 90);

const _clockSaveEvery = Duration(seconds: 5);

/// How many clubs a new manager gets to choose between.
const clubsOffered = 3;

/// Puts candidate clubs in the order they should be offered.
typedef ClubShuffle = void Function(List<String> teamIds);

void _randomOrder(List<String> teamIds) => teamIds.shuffle(Random.secure());

/// Owns the one running world: keeps its clock, applies orders and persists
/// both. Every method is synchronous, so requests cannot interleave inside it.
class WorldService {
  WorldService._(this.db, this.league, this._realNow, this._lastSeq);

  /// Replaced by tests that need to know which clubs will be offered.
  ClubShuffle shuffleClubs = _randomOrder;

  /// The clubs [accountId] may choose between. The choice is remembered, so
  /// asking again cannot re-roll it. A club that somebody else takes is
  /// replaced by another at random.
  List<String> offerFor(int accountId) {
    final free = [
      for (final t in league.teams)
        if (!league.managed.contains(t.id)) t.id
    ];
    final stored = db.offer(accountId);
    final offer = [
      for (final id in stored)
        if (free.contains(id)) id
    ];
    if (offer.length < clubsOffered) {
      final others = [
        for (final id in free)
          if (!offer.contains(id)) id
      ];
      shuffleClubs(others);
      offer.addAll(others.take(clubsOffered - offer.length));
    }
    if (offer.join(',') != stored.join(',')) db.saveOffer(accountId, offer);
    return offer;
  }

  /// Loads the stored world, or creates one, and catches up on time passed.
  static WorldService open(
    Database db, {
    int Function()? realNow,
    LeagueConfig config = const LeagueConfig(),
    String? secret,
    void Function(String message)? log,
    // A new world begins with its starting draft. Tests that want a season
    // straight away turn it off.
    bool startingDraft = true,
  }) {
    final now = realNow ?? () => DateTime.now().millisecondsSinceEpoch;
    final stored = db.loadWorld();

    if (stored == null) {
      final newSecret = secret ?? randomHex(32);
      final league = League.create(
          secret: newSecret,
          config: config,
          startingDraft: startingDraft,
          openClubs: true);
      db.createWorld(StoredWorld(
        secret: newSecret,
        engine: engineVersion,
        checkpoint: jsonEncode(league.toState()),
        checkpointSeq: 0,
        worldMs: 0,
        realMs: now(),
      ));
      log?.call('Created a new world.');
      return WorldService._(db, league, now, 0)
        .._attach()
        .._rebase(0);
    }

    if (stored.engine != engineVersion) {
      log?.call('The engine has changed since the last checkpoint. Finished '
          'games are kept; a round that was in progress is played again.');
    }
    final league = League.fromState(
      jsonDecode(stored.checkpoint) as Map<String, dynamic>,
      secret: stored.secret,
      resultFor: (season, fixtureId) {
        final body = db.result(fixtureId);
        if (body == null) {
          throw StateError('The result of $fixtureId is missing.');
        }
        return MatchData.fromJson(jsonDecode(body) as Map<String, dynamic>);
      },
    );
    final service = WorldService._(db, league, now, stored.checkpointSeq)
      .._attach();
    for (final (seq, command) in db.commandsAfter(stored.checkpointSeq)) {
      league.advanceTo(command['t'] as int);
      league.applyCommand(command);
      // Any checkpoint taken from here on includes this order.
      service._lastSeq = seq;
    }
    final away =
        (now() - stored.realMs).clamp(0, _maxCatchUp.inMilliseconds);
    final target = math.max(stored.worldMs + away, league.worldMs);
    league.advanceTo(target);
    // Tell every manager about updates they have not been told about. Saved at
    // once when no game is on, so a restart does not tell them again; during a
    // game it is saved at the next checkpoint instead.
    league.announceUpdates();
    if (!(league.currentRound?.opened ?? false)) {
      league.onCheckpoint?.call();
    }
    service
      .._rebase(target)
      ..saveClock();
    return service;
  }

  final Database db;
  final League league;
  final int Function() _realNow;
  int _lastSeq;

  /// Changes on every start, so clients refetch after a restart.
  final String bootId = randomHex(6);

  /// World milliseconds per real millisecond. Only development mode changes it,
  /// and it returns to 1 on restart.
  double _speed = 1;
  double get speed => _speed;

  int _anchorWorld = 0;
  int _anchorReal = 0;
  int _clockSavedAt = 0;

  String get revision => '$bootId:${league.revision}';

  void _attach() {
    league.onGameFinished = (season, round, fixture) => db.saveResult(
        season, fixture.id, jsonEncode(fixture.result!.toJson()));
    league.onCheckpoint = () => db.saveCheckpoint(
        jsonEncode(league.toState()), _lastSeq, engineVersion);
  }

  void _rebase(int worldMs) {
    _anchorWorld = worldMs;
    _anchorReal = _realNow();
  }

  int get _clock => math.max(league.worldMs,
      _anchorWorld + ((_realNow() - _anchorReal) * _speed).round());

  /// Brings the world up to the present. The scheduler calls this every second
  /// and each request calls it before reading or ordering.
  void tick() {
    if (_broken) {
      throw StateError('The world must be reloaded from the database.');
    }
    _advance(_clock);
    if (_realNow() - _clockSavedAt >= _clockSaveEvery.inMilliseconds) {
      saveClock();
    }
  }

  /// Set when a write fails part way: memory may then be ahead of the database,
  /// and only a restart is safe.
  bool _broken = false;

  T _guard<T>(T Function() change) {
    try {
      return change();
    } catch (_) {
      _broken = true;
      rethrow;
    }
  }

  void _advance(int worldMs) => _guard(() => league.advanceTo(worldMs));

  void saveClock() {
    _clockSavedAt = _realNow();
    db.saveClock(league.worldMs, _clockSavedAt);
  }

  /// Applies an order and stores it. [give] throws [ArgumentError] to refuse,
  /// before changing anything.
  void _order(Map<String, dynamic>? Function() give,
      [void Function()? alsoStore]) {
    tick();
    final season = league.season;
    final command = give();
    if (command == null) return;
    _guard(() => db.transaction(() {
          alsoStore?.call();
          _lastSeq = db.addCommand(season, command);
          saveClock();
        }));
    // Stored first, then acted on: an order may start a round this instant.
    _advance(_clock);
  }

  /// Removes an account from the game for good. A club it runs is run by the
  /// computer from now on. Returns that club's id, or null if it had none.
  String? removeAccount(int accountId) {
    final teamId = db.accountById(accountId)?.teamId;
    if (teamId == null || !league.managed.contains(teamId)) {
      tick();
      db.deleteAccount(accountId);
      return null;
    }
    _order(() => league.leave(teamId), () => db.deleteAccount(accountId));
    return teamId;
  }

  /// A manager builds the first free club as [city] and [mascot], first come
  /// first served. The club is chosen inside the same order that names it.
  void claimBuilt(int accountId, String city, String mascot) {
    if (db.accountById(accountId)?.teamId != null) {
      throw ArgumentError('You already manage a club.');
    }
    late String teamId;
    _order(() {
      final command = league.claimBuilt(city, mascot);
      teamId = command['team'] as String;
      return command;
    }, () => db.assignTeam(accountId, teamId));
  }

  void claim(int accountId, String teamId) {
    // Read afresh: the caller's copy may predate another claim.
    if (db.accountById(accountId)?.teamId != null) {
      throw ArgumentError('You already manage a club.');
    }
    if (league.managed.contains(teamId)) {
      throw ArgumentError('That club already has a manager.');
    }
    if (!offerFor(accountId).contains(teamId)) {
      throw ArgumentError('That club is not one of your choices.');
    }
    _order(
        () => league.claim(teamId), () => db.assignTeam(accountId, teamId));
  }

  ContractReply offerContract(
      String teamId, String playerId, ContractTerms terms) {
    late ContractReply answer;
    _order(() {
      final (command, reply) =
          league.offerContract(teamId, playerId, terms);
      answer = reply;
      return command;
    });
    return answer;
  }

  void cut(String teamId, String playerId, {String? prospectId}) => _order(
      () => league.cut(teamId, playerId, prospectId: prospectId));

  void setLetGo(String teamId, String playerId, bool letGo) =>
      _order(() => league.setLetGo(teamId, playerId, letGo));

  void placeBid(String teamId, String playerId, ContractTerms terms) =>
      _order(() => league.placeBid(teamId, playerId, terms));

  void withdrawBid(String teamId, String playerId) =>
      _order(() => league.withdrawBid(teamId, playerId));

  TradeReply proposeTrade(
      String teamId, String otherId, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    late TradeReply answer;
    _order(() {
      final (command, reply) = league.proposeTrade(teamId, otherId, give, get,
          cashGive: cashGive, cashGet: cashGet);
      answer = reply;
      // A refusal changes nothing, so there is nothing to store.
      return command;
    });
    return answer;
  }

  void answerTrade(String teamId, String offerId, bool accept) =>
      _order(() => league.answerTrade(teamId, offerId, accept));

  void cancelTrade(String teamId, String offerId) =>
      _order(() => league.cancelTrade(teamId, offerId));

  void hire(String teamId, String candidateId) =>
      _order(() => league.hire(teamId, candidateId));

  void dismiss(String teamId, StaffRole role) =>
      _order(() => league.dismiss(teamId, role));

  void resignStaff(String teamId, String id) =>
      _order(() => league.resignStaff(teamId, id));

  void upgrade(String teamId, Facility facility) =>
      _order(() => league.upgrade(teamId, facility));

  void hireScout(String teamId, String candidateId) =>
      _order(() => league.hireScout(teamId, candidateId));

  void releaseScout(String teamId, String scoutId) =>
      _order(() => league.releaseScout(teamId, scoutId));

  void assignScout(String teamId, String scoutId, ScoutTask task) =>
      _order(() => league.assignScout(teamId, scoutId, task));

  void scoutNow(String teamId, String playerId) =>
      _order(() => league.scoutNow(teamId, playerId));

  void scoutPriority(String teamId, String playerId) =>
      _order(() => league.scoutPriority(teamId, playerId));

  void scoutCancel(String teamId, String playerId) =>
      _order(() => league.scoutCancel(teamId, playerId));

  void draftPick(String teamId, String prospectId) =>
      _order(() => league.pick(teamId, prospectId));

  void callUp(String teamId, String prospectId) =>
      _order(() => league.callUp(teamId, prospectId));

  void releaseProspect(String teamId, String prospectId) =>
      _order(() => league.releaseProspect(teamId, prospectId));

  /// Debug tools: see [League.startMockDraft].
  void mockDraft(String teamId) =>
      _order(() => league.startMockDraft(teamId));

  void play(String teamId, String roundKey) =>
      _order(() => league.play(teamId, roundKey));

  void submitPlan(String teamId, GamePlan plan, {bool lines = false}) =>
      _order(() => league.submitPlan(teamId, plan, lines: lines));

  void submitTonight(String teamId, GamePlan? plan) =>
      _order(() => league.submitTonight(teamId, plan));

  void setNeeds(String teamId, List<Role> roles) =>
      _order(() => league.setNeeds(teamId, roles));

  // ----------------------------------------------- development clock control

  void setSpeed(double value) {
    tick();
    _rebase(league.worldMs);
    _speed = value;
  }

  void skipToFaceoff() {
    tick();
    final next = league.nextStartMs;
    if (next != null) _jump(next + 1000);
  }

  /// Plays the current round out. Returns false when it has not started yet,
  /// so there is nothing to finish.
  bool finishRound() {
    tick();
    final round = league.currentRound;
    if (round == null || !round.opened) return false;
    var at = league.worldMs;
    while (identical(league.currentRound, round)) {
      at += 5 * minute;
      _advance(at);
    }
    _jump(at);
    return true;
  }

  void _jump(int worldMs) {
    _advance(worldMs);
    _rebase(league.worldMs);
    saveClock();
  }
}
