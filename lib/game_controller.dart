// The app's link to the server: it keeps the league up to date and sends every
// order. A new server order needs a method here.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hockey_core/hockey_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'widgets/links.dart' show managementSection;

const _tokenKey = 'hockey_dynasty_token';
const _textScaleKey = 'setting_text_scale';
const _liveScoreKey = 'setting_live_score';
const _confirmTradesKey = 'setting_confirm_trades';

/// The text sizes a player can choose from.
const textScales = {'Smaller': .9, 'Normal': 1.0, 'Larger': 1.2};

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

  // Settings. They belong to this device, so they are kept in its preferences.
  double textScale = 1.0;
  bool showLiveScore = true;
  bool confirmTrades = false;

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

  /// Lines for the next game, as last sent, while that order is still on its
  /// way. [_tonightSent] says whether there is one.
  GamePlan? _pendingTonight;
  bool _tonightSent = false;

  /// Moves whenever an order starts or ends, to discard replies that were
  /// already on their way and may predate it.
  int _epoch = 0;

  Future<void> start() async {
    // Often enough to follow a one-minute game.
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    final prefs = await SharedPreferences.getInstance();
    _readSettings(prefs);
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

  void _readSettings(SharedPreferences prefs) {
    textScale = prefs.getDouble(_textScaleKey) ?? 1.0;
    showLiveScore = prefs.getBool(_liveScoreKey) ?? true;
    confirmTrades = prefs.getBool(_confirmTradesKey) ?? false;
  }

  /// Saved on this device at once. A preference that cannot be saved still
  /// applies until the app is closed.
  Future<void> _saveSetting(String key, Object value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value is double) {
        await prefs.setDouble(key, value);
      } else if (value is bool) {
        await prefs.setBool(key, value);
      }
    } catch (_) {}
  }

  void setTextScale(double value) {
    textScale = value;
    _saveSetting(_textScaleKey, value);
    _changed();
  }

  void setShowLiveScore(bool value) {
    showLiveScore = value;
    _saveSetting(_liveScoreKey, value);
    _changed();
  }

  void setConfirmTrades(bool value) {
    confirmTrades = value;
    _saveSetting(_confirmTradesKey, value);
    _changed();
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
    _tonightSent = false;
    lineDraft = null;
    tonightDraft = null;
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
      builder = reply['builder'] as Map<String, dynamic>?;
      connectionError = null;
      _changed();
    } on ApiException catch (e) {
      _failed(e);
    }
  }

  /// Every city and mascot, and which club holds each, as the server last said.
  Map<String, dynamic>? builder;

  /// A manager builds the first free club as [city] and [mascot]. Returns why
  /// it did not work, or null.
  Future<String?> claimBuilt(String city, String mascot) async {
    try {
      await api.post('claim', {'city': city, 'mascot': mascot});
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

  Set<String>? _rosterIds() => league == null
      ? null
      : {for (final p in league!.userTeam.roster) p.id};

  void _apply(Map<String, dynamic> reply) {
    final full = reply['league'];
    if (full != null) {
      final before = _rosterIds();
      league = LeagueView.fromJson((full as Map).cast());
      // After a trade or between seasons, a half-made lineup may name players
      // who have left.
      if (before != null && !setEquals(before, _rosterIds())) {
        lineDraft = null;
        tonightDraft = null;
      }
      // An order still on its way must not appear to be undone.
      if (_pending > 0 &&
          _pendingPlan != null &&
          validatePlan(league!.userTeam, _pendingPlan!) == null) {
        league!.userTeam.plan = _pendingPlan!;
      }
      if (_pending > 0 &&
          _tonightSent &&
          (_pendingTonight == null ||
              validatePlan(league!.userTeam, _pendingTonight!) == null)) {
        league!.userTeam.tonight = _pendingTonight;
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
        _tonightSent = false;
        if (e.status == 401) await _forget();
      }
      _pending--;
      _epoch++;
      if (_pending == 0) {
        _pendingPlan = null;
        _tonightSent = false;
      }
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

  /// [lines] says the manager has put the lines together.
  Future<String?> submitPlan(GamePlan plan, {bool lines = false}) {
    final view = league!;
    final problem = validatePlan(view.userTeam, plan);
    if (problem != null) return Future.value(problem);
    // Show the change at once; the server confirms it shortly.
    view.userTeam.plan = plan;
    if (lines) view.userTeam.linesChosen = true;
    _pendingPlan = plan;
    _changed();
    return _order(() => api
        .put('plan', {'plan': plan.toJson(), if (lines) 'lines': true}));
  }

  /// Copies the current plan, lets [change] edit it, then submits it.
  Future<String?> editPlan(void Function(GamePlan plan) change) {
    final plan = league!.userTeam.plan.copy();
    change(plan);
    return submitPlan(plan);
  }

  /// Sets the lines for the next game only, or clears them with null. The usual
  /// lines play again once that game has been played.
  Future<String?> submitTonight(GamePlan? plan) {
    final view = league!;
    if (plan != null) {
      final problem = validatePlan(view.userTeam, plan);
      if (problem != null) return Future.value(problem);
    }
    tonightDraft = null;
    view.userTeam.tonight = plan;
    _pendingTonight = plan;
    _tonightSent = true;
    _changed();
    return _order(() => api.post('plan/tonight', {'plan': plan?.toJson()}));
  }

  /// Sets the roles the club needs, for the scouts and the trade targets.
  Future<String?> setNeeds(Set<Role> roles) {
    final view = league!;
    view.userTeam.operations.needs
      ..clear()
      ..addAll(roles);
    _changed();
    return _order(() => api.post('scout/needs', {
          'roles': [for (final r in roles) r.name],
        }));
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
          data['message'] as String,
          talksOver: data['talksOver'] as bool);
    });
    return (reply, problem);
  }

  /// Releases a player. A prospect of the same position moves up into the spot,
  /// and [prospectId] says which one.
  Future<String?> cut(String playerId, {String? prospectId}) => _order(() =>
      api.post('contract/cut', {
        'playerId': playerId,
        'prospectId': ?prospectId,
      }));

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

  // ------------------------------------------------------- trades and the club

  /// Returns what came of the offer, or else why it could not be made.
  /// Money is in thousands, one side each way.
  Future<(TradeReply?, String?)> proposeTrade(
      String otherId, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) async {
    TradeReply? reply;
    final problem = await _order(() async {
      final data = await api.post('trade/propose', {
        'with': otherId,
        'give': give,
        'get': get,
        'cashGive': cashGive,
        'cashGet': cashGet,
      });
      reply = TradeReply(
          TradeOutcome.values.byName(data['outcome'] as String),
          data['message'] as String);
    });
    return (reply, problem);
  }

  Future<String?> answerTrade(String offerId, bool accept) => _order(() => api
      .post('trade/answer', {'offerId': offerId, 'accept': accept}));

  Future<String?> cancelTrade(String offerId) =>
      _order(() => api.post('trade/cancel', {'offerId': offerId}));

  Future<String?> hire(String candidateId) =>
      _order(() => api.post('staff/hire', {'candidateId': candidateId}));

  Future<String?> dismiss(StaffRole role) =>
      _order(() => api.post('staff/dismiss', {'role': role.name}));

  /// Signs a member of staff or a scout whose year is up for another.
  Future<String?> resignStaff(String id) =>
      _order(() => api.post('staff/resign', {'id': id}));

  Future<String?> upgrade(Facility facility) => _order(
      () => api.post('facility/upgrade', {'facility': facility.name}));

  // ---------------------------------------------------- scouting and the draft

  Future<String?> hireScout(String candidateId) => _order(
      () => api.post('scout/hire', {'candidateId': candidateId}));

  Future<String?> releaseScout(String scoutId) =>
      _order(() => api.post('scout/release', {'scoutId': scoutId}));

  Future<String?> assignScout(String scoutId, ScoutTask task) => _order(() =>
      api.post('scout/assign', {'scoutId': scoutId, 'task': task.name}));

  /// A player someone asked to trade for: their club, then the player. The
  /// trade screen takes it from here.
  (String, String)? wantedTrade;

  void lookToTrade(String teamId, String playerId) {
    wantedTrade = (teamId, playerId);
    show(managementSection, 1);
  }


  /// Two looks at a player in the next game, from the club's best scout.
  Future<String?> scoutNow(String playerId) => _order(() => api
      .post('scout/focus', {'playerId': playerId, 'mode': 'now'}));

  /// Puts a player first in line for the next game's scouting.
  Future<String?> scoutPriority(String playerId) => _order(() => api
      .post('scout/focus', {'playerId': playerId, 'mode': 'priority'}));

  /// Drops any scouting asked for on a player.
  Future<String?> scoutCancel(String playerId) => _order(() => api
      .post('scout/focus', {'playerId': playerId, 'mode': 'cancel'}));

  Future<String?> draftPick(String prospectId) =>
      _order(() => api.post('draft/pick', {'playerId': prospectId}));

  Future<String?> callUp(String prospectId) =>
      _order(() => api.post('prospect/callup', {'playerId': prospectId}));

  Future<String?> releaseProspect(String prospectId) => _order(
      () => api.post('prospect/release', {'playerId': prospectId}));

  // -------------------------------------------------------------- navigation

  /// The last place a shortcut asked to go, as (section, tab). [shortcuts]
  /// counts them, so that asking for the same place again still works.
  (int, int)? destination;
  int shortcuts = 0;

  void show(int section, int tab) {
    destination = (section, tab);
    shortcuts++;
    _changed();
  }

  // ------------------------------------------------------------------ inbox

  /// The newest news item already read, by this device.
  String? _readUpTo;
  String? _readTeam;

  String get _readKey => 'hockey_dynasty_inbox_${league?.userTeamId}';

  int get unreadNews {
    final news = league?.news ?? const <NewsItem>[];
    if (_readTeam != league?.userTeamId) _loadRead();
    final at = news.indexWhere((n) => '${n.timeMs}|${n.text}' == _readUpTo);
    return at < 0 ? news.length : at;
  }

  Future<void> _loadRead() async {
    final team = league?.userTeamId;
    _readTeam = team;
    _readUpTo = null;
    if (team == null) return;
    final prefs = await SharedPreferences.getInstance();
    _readUpTo = prefs.getString(_readKey);
    _changed();
  }

  Future<void> markNewsRead() async {
    final newest = league?.news.firstOrNull;
    if (newest == null) return;
    _readUpTo = '${newest.timeMs}|${newest.text}';
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_readKey, _readUpTo!);
  }

  // ------------------------------------------------------------- line draft

  /// Line changes that leave a spot empty. The server only takes complete
  /// lineups, so they wait here until every spot is filled.
  GamePlan? lineDraft;

  /// The same for the lines of the next game only.
  GamePlan? tonightDraft;

  /// The lineup as the squad screen should show it: the usual lines, or with
  /// [tonight], the lines for the next game.
  GamePlan linePlanFor({bool tonight = false}) => tonight
      ? tonightDraft ?? league!.userTeam.tonight ?? league!.userTeam.plan
      : lineDraft ??
          (league!.userTeam.linesChosen
              ? league!.userTeam.plan
              : _benched(league!.userTeam.plan));

  /// [plan] with every line and the goalies empty: how a new club's lines
  /// start.
  GamePlan _benched(GamePlan plan) {
    final empty = plan.copy();
    for (final group in [empty.forwardLines, empty.defensePairs, [empty.goalies]]) {
      for (final line in group) {
        line.fillRange(0, line.length, '');
      }
    }
    return empty;
  }

  GamePlan get linePlan => linePlanFor();

  int emptySlotsFor({bool tonight = false}) {
    final plan = tonight
        ? tonightDraft
        : lineDraft ??
            (league!.userTeam.linesChosen ? null : linePlanFor());
    if (plan == null) return 0;
    return [
      ...plan.forwardLines,
      ...plan.defensePairs,
      plan.goalies,
    ].expand((l) => l).where((id) => id.isEmpty).length;
  }

  int get emptySlots => emptySlotsFor();

  /// Moves players about, saving as soon as every spot is filled.
  Future<String?> editLines(void Function(GamePlan plan) change,
      {bool tonight = false}) {
    final next = linePlanFor(tonight: tonight).copy();
    change(next);
    if (tonight) {
      tonightDraft = next;
      if (emptySlotsFor(tonight: true) > 0) {
        _changed();
        return Future.value();
      }
      tonightDraft = null;
      return submitTonight(next);
    }
    lineDraft = next;
    if (emptySlots > 0) {
      _changed();
      return Future.value();
    }
    lineDraft = null;
    final saved = league!.userTeam.plan;
    // Tactics may have changed while the draft was open: keep the latest.
    return submitPlan(lines: true, GamePlan(
      forwardLines: next.forwardLines,
      defensePairs: next.defensePairs,
      goalies: next.goalies,
      powerPlay: next.powerPlay,
      penaltyKill: next.penaltyKill,
      roles: next.roles,
      shootout: next.shootout,
      tactics: saved.tactics,
      automation: saved.automation,
    ));
  }

  void discardLineDraft({bool tonight = false}) {
    if (tonight) {
      tonightDraft = null;
    } else {
      lineDraft = null;
    }
    _changed();
  }

  /// Asks for the next round to start. It does at once, unless other managers
  /// with games in it have yet to ask.
  Future<String?> play() {
    final round = league!.roundKey;
    return _order(() => api.post('play', {'round': round}));
  }


  /// Debug tools: a draft held the way the end of a season is, for testing.
  Future<String?> mockDraft() => _order(() => api.post('dev/mock-draft', {}));

  Future<String?> finishRound() =>
      _order(() => api.post('dev/clock', {'action': 'finishRound'}));

  Future<String?> setSpeed(int value) => _order(
      () => api.post('dev/clock', {'action': 'speed', 'speed': value}));

  /// Moves the shared clock to the next faceoff.
  Future<String?> jumpToFaceoff() =>
      _order(() => api.post('dev/clock', {'action': 'faceoff'}));

  /// Changes this account's password. The server signs out every session when
  /// it does, so this app is given a new one. Returns an explanation if it did
  /// not work.
  Future<String?> changePassword(String current, String next) async {
    try {
      final reply = await api
          .post('account/password', {'current': current, 'next': next});
      api.token = reply['token'] as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, api.token!);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// What the server says about itself, for the debug screen.
  Future<Map<String, dynamic>> serverInfo() => api.get('debug/info');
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
