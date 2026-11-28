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
    this.clientAddressHeader,
  });

  /// Lets any manager move the world clock. For local testing only.
  final bool devMode;
  final int passwordIterations;
  final int failedLoginsPer5Min;
  final int registrationsPerHour;

  /// Behind a hosting proxy every connection comes from the proxy, so rate
  /// limits read the visitor's address from this header instead. Name one only
  /// if the proxy always overwrites it: otherwise visitors can fake it.
  final String? clientAddressHeader;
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
      case 'GET api/teams':
        // A manager who has a club is offered no others.
        return _json({
          'teams': account.teamId == null ? _offeredTeams(account.id) : []
        });
      case 'POST api/claim':
        final body = await _body(request);
        // Bring the world up to date first, as claiming checks who is taken.
        world.tick();
        world.claim(account.id, _field<String>(body, 'teamId'));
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
        world.submitPlan(teamId, plan);
        return _json({'ok': true});
      case 'POST api/plan/auto':
        world.useCoachPlan(teamId);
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
          'offersLeft': reply.offersLeft,
        });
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
      case 'POST api/play':
        final body = await _body(request);
        world.play(teamId, _field<String>(body, 'round'));
        return _json({'ok': true});
      case 'POST api/dev/clock':
        if (!config.devMode) throw ApiError(404, 'Not found.');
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

  String _address(Request request) {
    final name = config.clientAddressHeader;
    if (name != null) {
      final forwarded = request.headers[name]?.trim();
      if (forwarded != null && forwarded.isNotEmpty) return forwarded;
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

  Response _startSession(Account account) {
    final token = randomHex(32);
    final now = DateTime.now();
    _db.deleteExpiredSessions(now.millisecondsSinceEpoch);
    _db.createSession(tokenDigest(token), account.id,
        now.add(_sessionLife).millisecondsSinceEpoch);
    return _json({'token': token, ..._profile(account)});
  }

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
        world.finishRound();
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
