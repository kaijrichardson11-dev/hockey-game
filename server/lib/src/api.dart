// Every web address the app uses (all under /api/): accounts, keeping the app up
// to date, each order and the debug tools.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hockey_core/engine.dart';
import 'package:shelf/shelf.dart';

import 'database.dart';
import 'passwords.dart';
import 'world_service.dart';

const _maxBodyBytes = 64 * 1024;
const _sessionLife = Duration(days: 30);
const _devSpeeds = [0, 1, 60, 600, 3600];
final _usernamePattern = RegExp(r'^[A-Za-z0-9_]{3,20}$');

class ApiConfig {
  const ApiConfig({
    this.devMode = false,
    this.passwordIterations = 210000,
    this.failedLoginsPer5Min = 10,
    this.registrationsPerHour = 10,
    this.behindCloudflare = false,
  });

  /// Shows the test controls in the app's own menus (clock speed in the app
  /// bar, finish round on the match screen). The debug screen offers the clock
  /// to every manager whatever this is set to.
  final bool devMode;
  final int passwordIterations;
  final int failedLoginsPer5Min;
  final int registrationsPerHour;

  /// Set when a Cloudflare Tunnel is the only way in. Visitors are then told
  /// apart by the address Cloudflare reports, instead of all sharing the
  /// tunnel's address.
  final bool behindCloudflare;
}

class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
}

/// Sliding-window counter, per key.
class _RateLimit {
  _RateLimit(this.limit, this.window);
  final int limit;
  final Duration window;
  final Map<String, List<DateTime>> _hits = {};

  bool exceeded(String key) {
    final cutoff = DateTime.now().subtract(window);
    final list = _hits[key]?..removeWhere((t) => t.isBefore(cutoff));
    if (list != null && list.isEmpty) _hits.remove(key);
    return (list?.length ?? 0) >= limit;
  }

  void record(String key) => (_hits[key] ??= []).add(DateTime.now());
}

/// The HTTP interface. A manager's club always comes from their session, never
/// from the request, so nobody can give orders for another club.
class Api {
  Api(this.world, {this.config = const ApiConfig()})
      : _failedLogins = _RateLimit(
            config.failedLoginsPer5Min, const Duration(minutes: 5)),
        _registrations = _RateLimit(
            config.registrationsPerHour, const Duration(hours: 1));

  final WorldService world;
  final ApiConfig config;
  final _RateLimit _failedLogins;
  final _RateLimit _registrations;
  int _hashing = 0;

  Database get _db => world.db;
  League get _league => world.league;

  Future<Response> handle(Request request) async {
    try {
      return await _route(request);
    } on ApiError catch (e) {
      return _json({'error': e.message}, e.status);
    } on ArgumentError catch (e) {
      return _json({'error': '${e.message}'}, 400);
    } catch (error, stack) {
      stderr.writeln('Request failed: $error\n$stack');
      return _json({'error': 'The server hit an unexpected error.'}, 500);
    }
  }

  Response _json(Object? body, [int status = 200]) => Response(
        status,
        body: jsonEncode(body),
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
          'x-content-type-options': 'nosniff',
        },
      );

  Future<Response> _route(Request request) async {
    final path = request.url.path;
    final route = '${request.method} $path';

    switch (route) {
      case 'POST api/register':
        return _register(request);
      case 'POST api/login':
        return _login(request);
    }

    final token = _token(request);
    final account = token == null
        ? null
        : _db.accountForSession(
            tokenDigest(token), DateTime.now().millisecondsSinceEpoch);
    if (account == null) throw ApiError(401, 'Please sign in.');

    switch (route) {
      case 'POST api/logout':
        _db.deleteSession(tokenDigest(token!));
        return _json({'ok': true});
      case 'GET api/me':
        return _json(_profile(account));
      case 'POST api/account/password':
        return _changePassword(request, account);
      case 'GET api/debug/info':
        return _json(_debugInfo());
      case 'GET api/teams':
        // A manager who has a club is offered no others.
        return _json({
          'teams': account.teamId == null ? _offeredTeams(account.id) : [],
          // Every city and mascot, and who holds it.
          'builder': _league.builderOptions(),
        });
      case 'POST api/claim':
        final body = await _body(request);
        // Bring the world up to date first, as claiming checks who is taken.
        world.tick();
        if (body.containsKey('city')) {
          world.claimBuilt(account.id, _field<String>(body, 'city'),
              _field<String>(body, 'mascot'));
        } else {
          world.claim(account.id, _field<String>(body, 'teamId'));
        }
        return _json({'ok': true});
    }

    // Everything below needs a club.
    final teamId = account.teamId;
    if (teamId == null) throw ApiError(409, 'Choose a club first.');

    switch (route) {
      case 'GET api/sync':
        return _sync(teamId, request.url.queryParameters['rev']);
      case 'PUT api/plan':
        final body = await _body(request);
        final GamePlan plan;
        try {
          plan = GamePlan.fromJson(
              (body['plan'] as Map).cast<String, dynamic>());
        } catch (_) {
          throw ApiError(400, 'That game plan could not be read.');
        }
        world.submitPlan(teamId, plan, lines: body['lines'] == true);
        return _json({'ok': true});
      case 'POST api/plan/tonight':
        final body = await _body(request);
        // Null clears the lines for the next game.
        final GamePlan? tonight;
        if (body['plan'] == null) {
          tonight = null;
        } else {
          try {
            tonight = GamePlan.fromJson(
                (body['plan'] as Map).cast<String, dynamic>());
          } catch (_) {
            throw ApiError(400, 'That game plan could not be read.');
          }
        }
        world.submitTonight(teamId, tonight);
        return _json({'ok': true});
      case 'POST api/contract/offer':
        final body = await _body(request);
        final reply = world.offerContract(
          teamId,
          _field<String>(body, 'playerId'),
          ContractTerms(
              _field<int>(body, 'salary'), _field<int>(body, 'years')),
        );
        return _json({
          'accepted': reply.accepted,
          'message': reply.message,
          'talksOver': reply.talksOver,
        });
      case 'POST api/contract/cut':
        final body = await _body(request);
        // The prospect who takes the spot, when the club has any.
        final prospect = body['prospectId'];
        world.cut(teamId, _field<String>(body, 'playerId'),
            prospectId: prospect is String ? prospect : null);
        return _json({'ok': true});

      case 'POST api/contract/letgo':
        final body = await _body(request);
        world.setLetGo(teamId, _field<String>(body, 'playerId'),
            _field<bool>(body, 'letGo'));
        return _json({'ok': true});
      case 'POST api/freeagent/bid':
        final body = await _body(request);
        world.placeBid(
          teamId,
          _field<String>(body, 'playerId'),
          ContractTerms(
              _field<int>(body, 'salary'), _field<int>(body, 'years')),
        );
        return _json({'ok': true});
      case 'POST api/freeagent/withdraw':
        final body = await _body(request);
        world.withdrawBid(teamId, _field<String>(body, 'playerId'));
        return _json({'ok': true});
      case 'POST api/trade/propose':
        final body = await _body(request);
        final reply = world.proposeTrade(
          teamId,
          _field<String>(body, 'with'),
          _ids(body, 'give'),
          _ids(body, 'get'),
          cashGive: _money(body, 'cashGive'),
          cashGet: _money(body, 'cashGet'),
        );
        return _json(
            {'outcome': reply.outcome.name, 'message': reply.message});
      case 'POST api/trade/answer':
        final body = await _body(request);
        world.answerTrade(teamId, _field<String>(body, 'offerId'),
            _field<bool>(body, 'accept'));
        return _json({'ok': true});
      case 'POST api/trade/cancel':
        final body = await _body(request);
        world.cancelTrade(teamId, _field<String>(body, 'offerId'));
        return _json({'ok': true});
      case 'POST api/staff/hire':
        final body = await _body(request);
        world.hire(teamId, _field<String>(body, 'candidateId'));
        return _json({'ok': true});
      case 'POST api/staff/dismiss':
        final body = await _body(request);
        world.dismiss(teamId, _choice(body, 'role', StaffRole.values));
        return _json({'ok': true});
      case 'POST api/staff/resign':
        final body = await _body(request);
        world.resignStaff(teamId, _field<String>(body, 'id'));
        return _json({'ok': true});
      case 'POST api/facility/upgrade':
        final body = await _body(request);
        world.upgrade(teamId, _choice(body, 'facility', Facility.values));
        return _json({'ok': true});
      case 'POST api/scout/hire':
        final body = await _body(request);
        world.hireScout(teamId, _field<String>(body, 'candidateId'));
        return _json({'ok': true});
      case 'POST api/scout/release':
        final body = await _body(request);
        world.releaseScout(teamId, _field<String>(body, 'scoutId'));
        return _json({'ok': true});
      case 'POST api/scout/needs':
        final body = await _body(request);
        world.setNeeds(teamId, _choices(body, 'roles', Role.values));
        return _json({'ok': true});
      case 'POST api/scout/assign':
        final body = await _body(request);
        world.assignScout(teamId, _field<String>(body, 'scoutId'),
            _choice(body, 'task', ScoutTask.values));
        return _json({'ok': true});
      case 'POST api/scout/focus':
        final body = await _body(request);
        final playerId = _field<String>(body, 'playerId');
        switch (_field<String>(body, 'mode')) {
          case 'now':
            world.scoutNow(teamId, playerId);
          case 'priority':
            world.scoutPriority(teamId, playerId);
          case 'cancel':
            world.scoutCancel(teamId, playerId);
          default:
            throw ApiError(400, 'Unknown scouting order.');
        }
        return _json({'ok': true});
      case 'POST api/draft/pick':
        final body = await _body(request);
        world.draftPick(teamId, _field<String>(body, 'playerId'));
        return _json({'ok': true});
      case 'POST api/prospect/callup':
        final body = await _body(request);
        world.callUp(teamId, _field<String>(body, 'playerId'));
        return _json({'ok': true});
      case 'POST api/prospect/release':
        final body = await _body(request);
        world.releaseProspect(teamId, _field<String>(body, 'playerId'));
        return _json({'ok': true});
      case 'POST api/play':
        final body = await _body(request);
        world.play(teamId, _field<String>(body, 'round'));
        return _json({'ok': true});
      case 'POST api/dev/mock-draft':
        world.mockDraft(teamId);
        return _json({'ok': true});
      case 'POST api/dev/clock':
        return _devClock(await _body(request));
    }

    if (request.method == 'GET' && path.startsWith('api/games/')) {
      return _game(path.substring('api/games/'.length));
    }
    throw ApiError(404, 'Not found.');
  }

  String? _token(Request request) {
    final header = request.headers['authorization'];
    return header != null && header.startsWith('Bearer ')
        ? header.substring(7)
        : null;
  }

  Future<Map<String, dynamic>> _body(Request request) async {
    final type = request.headers['content-type'] ?? '';
    if (!type.startsWith('application/json')) {
      throw ApiError(415, 'Send JSON.');
    }
    final bytes = <int>[];
    var received = 0;
    await for (final chunk in request.read()) {
      received += chunk.length;
      // Keep nothing past the limit, but read a modest overrun to the end so
      // the sender gets the reply. Anything far larger is simply cut off.
      if (received <= _maxBodyBytes) bytes.addAll(chunk);
      if (received > _maxBodyBytes * 16) break;
    }
    if (received > _maxBodyBytes) {
      throw ApiError(413, 'That request is too large.');
    }
    try {
      return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError(400, 'That request is not valid JSON.');
    }
  }

  T _field<T>(Map<String, dynamic> body, String name) {
    final value = body[name];
    if (value is T) return value;
    throw ApiError(400, 'Missing or invalid "$name".');
  }

  /// A short list of player ids.
  List<String> _ids(Map<String, dynamic> body, String name) {
    final value = _field<List<dynamic>>(body, name);
    if (value.length <= maxTradePlayers && value.every((e) => e is String)) {
      return value.cast<String>().toList();
    }
    throw ApiError(400, 'Missing or invalid "$name".');
  }

  /// Money in a trade, in thousands. Missing means none.
  int _money(Map<String, dynamic> body, String name) {
    final value = body[name];
    if (value == null) return 0;
    if (value is int) return value;
    throw ApiError(400, 'Missing or invalid "$name".');
  }

  T _choice<T extends Enum>(
      Map<String, dynamic> body, String name, List<T> options) {
    final value = options.asNameMap()[_field<String>(body, name)];
    if (value != null) return value;
    throw ApiError(400, 'Missing or invalid "$name".');
  }

  /// A short list of [options], by name. Missing or unknown names are refused.
  List<T> _choices<T extends Enum>(
      Map<String, dynamic> body, String name, List<T> options) {
    final value = _field<List<dynamic>>(body, name);
    final names = options.asNameMap();
    if (value.length > options.length) {
      throw ApiError(400, 'Missing or invalid "$name".');
    }
    return [
      for (final e in value)
        names[e] ?? (throw ApiError(400, 'Missing or invalid "$name".'))
    ];
  }

  String _address(Request request) {
    if (config.behindCloudflare) {
      // Cloudflare replaces any value a visitor sends with the real address.
      final reported = request.headers['cf-connecting-ip'];
      if (reported != null && reported.isNotEmpty) return reported;
    }
    final info = request.context['shelf.io.connection_info'];
    return info is HttpConnectionInfo ? info.remoteAddress.address : 'local';
  }

  // ---------------------------------------------------------------- accounts

  /// Password hashing is deliberately slow, so only a few may run at once.
  Future<String> _hash(String password, String salt, int iterations) async {
    if (_hashing >= 4) throw ApiError(429, 'The server is busy. Try again.');
    _hashing++;
    try {
      return await hashPassword(password, salt, iterations);
    } finally {
      _hashing--;
    }
  }

  Future<Response> _register(Request request) async {
    final body = await _body(request);
    final username = _field<String>(body, 'username');
    final password = _field<String>(body, 'password');
    if (!_usernamePattern.hasMatch(username)) {
      throw ApiError(400,
          'User names are 3 to 20 letters, numbers or underscores.');
    }
    if (password.length < 8 || password.length > 128) {
      throw ApiError(400, 'Passwords are 8 to 128 characters.');
    }
    final address = _address(request);
    if (_registrations.exceeded(address)) {
      throw ApiError(429, 'Too many new accounts. Try again later.');
    }
    _registrations.record(address);
    final salt = randomHex(16);
    final hash = await _hash(password, salt, config.passwordIterations);
    final id =
        _db.createAccount(username, salt, hash, config.passwordIterations);
    if (id == null) throw ApiError(409, 'That user name is taken.');
    return _startSession(_db.accountByName(username)!);
  }

  Future<Response> _login(Request request) async {
    final body = await _body(request);
    final username = _field<String>(body, 'username');
    final password = _field<String>(body, 'password');
    if (username.length > 20 || password.length > 128) {
      throw ApiError(401, 'Wrong user name or password.');
    }
    final key = '${_address(request)} ${username.toLowerCase()}';
    if (_failedLogins.exceeded(key)) {
      throw ApiError(429, 'Too many attempts. Wait a few minutes.');
    }
    final account = _db.accountByName(username);
    // Hash even for unknown names, so timing does not reveal who exists.
    final hash = await _hash(password, account?.salt ?? 'unknown',
        account?.iterations ?? config.passwordIterations);
    if (account == null || !constantTimeEquals(hash, account.passwordHash)) {
      _failedLogins.record(key);
      throw ApiError(401, 'Wrong user name or password.');
    }
    return _startSession(account);
  }

  Response _startSession(Account account) =>
      _json({'token': _newSession(account.id), ..._profile(account)});

  String _newSession(int accountId) {
    final token = randomHex(32);
    final now = DateTime.now();
    _db.deleteExpiredSessions(now.millisecondsSinceEpoch);
    _db.createSession(tokenDigest(token), accountId,
        now.add(_sessionLife).millisecondsSinceEpoch);
    return token;
  }

  /// Any manager may change their own password. Changing it signs out every
  /// session, so this one is given a fresh token in the reply.
  Future<Response> _changePassword(Request request, Account account) async {
    final body = await _body(request);
    final current = _field<String>(body, 'current');
    final next = _field<String>(body, 'next');
    if (next.length < 8 || next.length > 128) {
      throw ApiError(400, 'Passwords are 8 to 128 characters.');
    }
    final key = 'password ${account.username.toLowerCase()}';
    if (_failedLogins.exceeded(key)) {
      throw ApiError(429, 'Too many attempts. Wait a few minutes.');
    }
    final check = current.length > 128
        ? null
        : await _hash(current, account.salt, account.iterations);
    if (check == null || !constantTimeEquals(check, account.passwordHash)) {
      _failedLogins.record(key);
      throw ApiError(401, 'That is not your current password.');
    }
    final salt = randomHex(16);
    final hash = await _hash(next, salt, config.passwordIterations);
    _db.setPassword(account.id, salt, hash, config.passwordIterations);
    return _json({'token': _newSession(account.id)});
  }

  /// What the debug screen shows about the server. Nothing hidden is in here.
  Map<String, dynamic> _debugInfo() => {
        'engineVersion': engineVersion,
        'world': _league.worldMs,
        'speed': world.speed,
        'revision': world.revision,
        'devMode': config.devMode,
      };

  Map<String, dynamic> _profile(Account account) => {
        'username': account.username,
        'teamId': account.teamId,
        'devMode': config.devMode,
      };

  // ------------------------------------------------------------------- world

  List<Map<String, dynamic>> _offeredTeams(int accountId) => [
        for (final t in world.offerFor(accountId).map(_league.team))
          {
            'id': t.id,
            'name': t.name,
            'abbr': t.abbreviation,
            'color': t.color,
          }
      ];

  /// What the app polls: the clock and live scores always, the whole league
  /// only when [knownRevision] is out of date.
  Response _sync(String teamId, String? knownRevision) {
    world.tick();
    final round = _league.currentRound;
    MatchData? mine;
    for (final f in round?.games ?? const <Fixture>[]) {
      if (f.involves(teamId)) mine = f.data;
    }
    return _json({
      'rev': world.revision,
      'world': _league.worldMs,
      'speed': world.speed,
      if (knownRevision != world.revision)
        'league': publicLeague(_league, teamId, _db.managers()),
      'live': [
        for (final f in round?.games ?? const <Fixture>[]) publicFixture(f)
      ],
      'game': mine?.toJson(),
    });
  }

  Response _game(String fixtureId) {
    world.tick();
    var data = _league.fixture(fixtureId)?.data;
    if (data == null) {
      // Earlier seasons live only in the database.
      final stored = _db.result(fixtureId);
      if (stored != null) {
        data = MatchData.fromJson(jsonDecode(stored) as Map<String, dynamic>);
      }
    }
    if (data == null) throw ApiError(404, 'That game has not been played.');
    return _json(data.toJson());
  }

  Response _devClock(Map<String, dynamic> body) {
    switch (_field<String>(body, 'action')) {
      case 'faceoff':
        world.skipToFaceoff();
      case 'finishRound':
        if (!world.finishRound()) {
          throw ApiError(409, 'That round has not started. Jump to faceoff first.');
        }
      case 'speed':
        final speed = _field<int>(body, 'speed');
        if (!_devSpeeds.contains(speed)) {
          throw ApiError(400, 'Unsupported speed.');
        }
        world.setSpeed(speed.toDouble());
      default:
        throw ApiError(400, 'Unknown clock action.');
    }
    return _json({'ok': true});
  }
}
