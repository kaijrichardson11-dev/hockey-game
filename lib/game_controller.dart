import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hockey_core/hockey_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

const _tokenKey = 'hockey_dynasty_token';

enum Stage { connecting, signedOut, choosingClub, playing }

/// One of the clubs the server is offering this manager.
class ClubOption {
  ClubOption(this.id, this.name, this.abbreviation, this.color);
  final String id;
  final String name;
  final String abbreviation;
  final int color;
}

/// The app's connection to the server. The server owns the world: this keeps a
/// copy of what this manager may see, refreshes it, and sends orders.
class GameController extends ChangeNotifier {
  GameController({ApiClient? api})
      : api = api ?? ApiClient(defaultServerUrl());

  final ApiClient api;

  Stage stage = Stage.connecting;
  String? username;
  bool devMode = false;

  /// World seconds per real second. Always 1 unless a development server says
  /// otherwise.
  double speed = 1;

  /// Set while the server cannot be reached.
  String? connectionError;

  LeagueView? league;

  /// This club's game in the current round, once it has started.
  MatchData? myGame;

  List<ClubOption> clubs = [];

  String? _revision;
  Timer? _timer;
  int _ticks = 0;
  bool _polling = false;
  bool _disposed = false;

  final Map<String, MatchData> _games = {};
  final Map<String, int> _watched = {};

  /// Orders are sent one at a time, in the order they were given.
  Future<void> _queue = Future.value();
  int _pending = 0;
  GamePlan? _pendingPlan;

  /// Moves whenever an order starts or ends, to discard replies that were
  /// already on their way and may predate it.
  int _epoch = 0;

  Future<void> start() async {
    // Often enough to follow a one-minute game.
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_tokenKey);
    if (api.token == null) {
      stage = Stage.signedOut;
      _changed();
    } else {
      await _resume();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _tick() {
    _ticks++;
    switch (stage) {
      case Stage.connecting:
        if (api.token != null && _ticks % 6 == 0) _resume();
      case Stage.choosingClub:
        if (_ticks % 6 == 0) _loadClubs();
      case Stage.playing:
        // Between games there is much less to follow.
        final live = myGame != null && !myGame!.finished;
        if (live || _watched.isNotEmpty || _ticks.isEven) poll();
      case Stage.signedOut:
        break;
    }
  }

  /// Handles failures the same way for every background request.
  void _failed(ApiException e) {
    if (e.status == 401) {
      _forget();
    } else {
      connectionError = e.message;
    }
    _changed();
  }

  Future<void> _resume() async {
    try {
      final profile = await api.get('me');
      connectionError = null;
      await _enter(profile);
    } on ApiException catch (e) {
      _failed(e);
    }
  }

  Future<void> _enter(Map<String, dynamic> profile) async {
    username = profile['username'] as String;
    devMode = profile['devMode'] as bool;
    if (profile['teamId'] == null) {
      stage = Stage.choosingClub;
      await _loadClubs();
    } else {
      stage = Stage.playing;
      await poll();
    }
    _changed();
  }

  // ---------------------------------------------------------------- accounts

  /// Returns an explanation if it did not work.
  Future<String?> signIn(String name, String password,
      {bool create = false}) async {
    try {
      final reply = await api.post(create ? 'register' : 'login',
          {'username': name, 'password': password});
      api.token = reply['token'] as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, api.token!);
      connectionError = null;
      await _enter(reply);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> signOut() async {
    try {
      await api.post('logout');
    } on ApiException {
      // Signing out locally still works with the server away.
    }
    await _forget();
  }

  Future<void> _forget() async {
    api.token = null;
    stage = Stage.signedOut;
    username = null;
    league = null;
    myGame = null;
    connectionError = null;
    _revision = null;
    _pendingPlan = null;
    lineDraft = null;
    _games.clear();
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<void> _loadClubs() async {
    try {
      final reply = await api.get('teams');
      if (stage != Stage.choosingClub) return;
      clubs = [
        for (final t in reply['teams'] as List)
          ClubOption(
            (t as Map)['id'] as String,
            t['name'] as String,
            t['abbr'] as String,
            t['color'] as int,
          )
      ];
      connectionError = null;
      _changed();
    } on ApiException catch (e) {
      _failed(e);
    }
  }

  Future<String?> claim(String teamId) async {
    try {
      await api.post('claim', {'teamId': teamId});
      stage = Stage.playing;
      _revision = null;
      await poll();
      _changed();
      return null;
    } on ApiException catch (e) {
      await _loadClubs();
      return e.message;
    }
  }

  // ------------------------------------------------------------------- world

  /// Fetches the latest from the server.
  Future<void> poll() async {
    if (_polling || stage != Stage.playing) return;
    _polling = true;
    final epoch = _epoch;
    try {
      final known = _revision;
      final reply = await api.get(known == null
          ? 'sync'
          : 'sync?rev=${Uri.encodeQueryComponent(known)}');
      if (epoch != _epoch || stage != Stage.playing) return;
      _apply(reply);
      await _refreshWatched();
      connectionError = null;
      _changed();
    } on ApiException catch (e) {
      _failed(e);
    } finally {
      _polling = false;
    }
  }

  void _apply(Map<String, dynamic> reply) {
    final full = reply['league'];
    if (full != null) {
      final before = league == null ? null : (league!.season, league!.phase);
      league = LeagueView.fromJson((full as Map).cast());
      // Rosters change between seasons, so a half-made lineup may name
      // players who have left.
      if (before != null &&
          before != (league!.season, league!.phase) &&
          (before.$1 != league!.season || league!.phase.betweenSeasons)) {
        lineDraft = null;
      }
      // An order still on its way must not appear to be undone.
      if (_pending > 0 && _pendingPlan != null) {
        league!.userTeam.plan = _pendingPlan!;
      }
    }
    final view = league;
    if (view == null) return;
    _revision = reply['rev'] as String;
    view.worldMs = reply['world'] as int;
    speed = (reply['speed'] as num).toDouble();
    final round = view.currentRound;
    if (round != null) {
      final live = {
        for (final f in reply['live'] as List)
          (f as Map)['id'] as String:
              FixtureView.fromJson(f.cast<String, dynamic>())
      };
      for (final f in round.games) {
        final newer = live[f.id];
        if (newer != null) f.update(newer);
      }
    }
    final game = reply['game'];
    myGame = game == null ? null : MatchData.fromJson((game as Map).cast());
    final mine = myGame;
    if (mine != null && _watched.containsKey(mine.id)) _games[mine.id] = mine;
  }

  /// A game a screen is showing, or null until it has arrived.
  MatchData? game(String id) => myGame?.id == id ? myGame : _games[id];

  void watch(String id) {
    _watched[id] = (_watched[id] ?? 0) + 1;
    final mine = myGame;
    if (mine?.id == id) {
      _games[id] = mine!;
    } else {
      _refresh(id);
    }
  }

  void unwatch(String id) {
    final left = (_watched[id] ?? 1) - 1;
    if (left > 0) {
      _watched[id] = left;
    } else {
      _watched.remove(id);
    }
  }

  Future<void> _refreshWatched() async {
    for (final id in _watched.keys.toList()) {
      if (id != myGame?.id && !(_games[id]?.finished ?? false)) {
        await _refresh(id);
      }
    }
  }

  Future<void> _refresh(String id) async {
    try {
      _games[id] = MatchData.fromJson(await api.get('games/$id'));
      _changed();
    } on ApiException catch (e) {
      // 404 just means the puck has not dropped.
      if (e.status != 404) _failed(e);
    }
  }

  // ------------------------------------------------------------------ orders

  /// Returns an explanation if the server did not accept the order.
  Future<String?> _order(Future<void> Function() send) {
    _epoch++;
    _pending++;
    final done = Completer<String?>();
    _queue = _queue.then((_) async {
      String? problem;
      try {
        await send();
      } on ApiException catch (e) {
        problem = e.message;
        _pendingPlan = null;
        if (e.status == 401) await _forget();
      }
      _pending--;
      _epoch++;
      if (_pending == 0) _pendingPlan = null;
      // Fetch everything again, which also undoes a refused change.
      _revision = null;
      await _pollNow();
      done.complete(problem);
    });
    return done.future;
  }

  /// Like [poll], but waits for one already in flight to finish first.
  Future<void> _pollNow() async {
    while (_polling) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await poll();
  }

  Future<String?> submitPlan(GamePlan plan) {
    final view = league!;
    final problem = validatePlan(view.userTeam, plan);
    if (problem != null) return Future.value(problem);
    // Show the change at once; the server confirms it shortly.
    view.userTeam.plan = plan;
    _pendingPlan = plan;
    _changed();
    return _order(() => api.put('plan', {'plan': plan.toJson()}));
  }

  /// Copies the current plan, lets [change] edit it, then submits it.
  Future<String?> editPlan(void Function(GamePlan plan) change) {
    final plan = league!.userTeam.plan.copy();
    change(plan);
    return submitPlan(plan);
  }

  // --------------------------------------------------------------- contracts

  /// Sends an offer. Returns the player's answer, or else why the offer never
  /// reached them.
  Future<(ContractReply?, String?)> offerContract(
      String playerId, ContractTerms terms) async {
    ContractReply? reply;
    final problem = await _order(() async {
      final data = await api.post('contract/offer', {
        'playerId': playerId,
        'salary': terms.salary,
        'years': terms.years,
      });
      reply = ContractReply(data['accepted'] as bool,
          data['message'] as String, data['offersLeft'] as int);
    });
    return (reply, problem);
  }

  Future<String?> setLetGo(String playerId, bool letGo) => _order(() =>
      api.post('contract/letgo', {'playerId': playerId, 'letGo': letGo}));

  Future<String?> placeBid(String playerId, ContractTerms terms) =>
      _order(() => api.post('freeagent/bid', {
            'playerId': playerId,
            'salary': terms.salary,
            'years': terms.years,
          }));

  Future<String?> withdrawBid(String playerId) => _order(
      () => api.post('freeagent/withdraw', {'playerId': playerId}));

  // ------------------------------------------------------------- line draft

  /// Line changes that leave a spot empty. The server only takes complete
  /// lineups, so they wait here until every spot is filled.
  GamePlan? lineDraft;

  /// The lineup as the squad screen should show it.
  GamePlan get linePlan => lineDraft ?? league!.userTeam.plan;

  int get emptySlots {
    final plan = lineDraft;
    if (plan == null) return 0;
    return [
      ...plan.forwardLines,
      ...plan.defensePairs,
      plan.goalies,
      ...plan.powerPlay,
      ...plan.penaltyKill,
    ].expand((l) => l).where((id) => id.isEmpty).length;
  }

  /// Moves players about, saving as soon as every spot is filled.
  Future<String?> editLines(void Function(GamePlan plan) change) {
    final next = linePlan.copy();
    change(next);
    lineDraft = next;
    if (emptySlots > 0) {
      _changed();
      return Future.value();
    }
    lineDraft = null;
    final saved = league!.userTeam.plan;
    // Tactics may have changed while the draft was open: keep the latest.
    return submitPlan(GamePlan(
      forwardLines: next.forwardLines,
      defensePairs: next.defensePairs,
      goalies: next.goalies,
      powerPlay: next.powerPlay,
      penaltyKill: next.penaltyKill,
      tactics: saved.tactics,
      automation: saved.automation,
    ));
  }

  void discardLineDraft() {
    lineDraft = null;
    _changed();
  }

  Future<String?> useCoachLines() {
    lineDraft = null;
    return _order(() => api.post('plan/auto'));
  }

  /// Asks for the next round to start. It does at once, unless other managers
  /// with games in it have yet to ask.
  Future<String?> play() {
    final round = league!.roundKey;
    return _order(() => api.post('play', {'round': round}));
  }


  Future<String?> finishRound() =>
      _order(() => api.post('dev/clock', {'action': 'finishRound'}));

  Future<String?> setSpeed(int value) => _order(
      () => api.post('dev/clock', {'action': 'speed', 'speed': value}));
}

class GameScope extends InheritedNotifier<GameController> {
  const GameScope({
    super.key,
    required GameController controller,
    required super.child,
  }) : super(notifier: controller);

  static GameController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GameScope>()!.notifier!;

  /// The controller without rebuilding when it changes.
  static GameController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<GameScope>()!.notifier!;
}
