import 'dart:convert';
import 'dart:io';

import 'package:hockey_core/engine.dart';
import 'package:hockey_server/hockey_server.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:test/test.dart';

/// A real clock that tests can move.
class FakeClock {
  int now = 1000000000000;
  int call() => now;
  void pass(Duration d) => now += d.inMilliseconds;
}

/// Offers t0, t1 and t14 first, then the rest.
void predictableClubs(List<String> ids) {
  const first = ['t0', 't1', 't14'];
  int rank(String id) =>
      first.contains(id) ? first.indexOf(id) : 3 + int.parse(id.substring(1));
  ids.sort((a, b) => rank(a).compareTo(rank(b)));
}

class Reply {
  Reply(this.status, this.body, this.raw);
  final int status;
  final Map<String, dynamic> body;
  final String raw;
}

class Harness {
  Harness._(this.world, this.server);

  static Future<Harness> start({
    Database? db,
    FakeClock? clock,
    bool dev = false,
    int failedLogins = 10,
    int registrations = 100,
    bool behindCloudflare = false,
  }) async {
    final time = clock ?? FakeClock();
    final world = WorldService.open(db ?? Database.memory(),
        realNow: time.call,
        secret: 'server-test',
        config: const LeagueConfig(firstRoundDelayMinutes: 5),
        startingDraft: false);
    // Most tests need to know which clubs will be on offer.
    world.shuffleClubs = predictableClubs;
    final api = Api(world,
        config: ApiConfig(
            devMode: dev,
            passwordIterations: 100,
            failedLoginsPer5Min: failedLogins,
            registrationsPerHour: registrations,
            behindCloudflare: behindCloudflare));
    return Harness._(world, await io.serve(api.handle, '127.0.0.1', 0));
  }

  final WorldService world;
  final HttpServer server;

  Future<void> stop() async {
    await server.close(force: true);
  }

  Future<Reply> send(String method, String path,
      {String? token,
      Object? json,
      String? raw,
      String? contentType,
      Map<String, String>? headers}) async {
    final request = http.Request(
        method, Uri.parse('http://127.0.0.1:${server.port}/$path'));
    if (headers != null) request.headers.addAll(headers);
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (json != null || raw != null) {
      request.bodyBytes = utf8.encode(raw ?? jsonEncode(json));
      request.headers['content-type'] = contentType ?? 'application/json';
    }
    final response = await http.Response.fromStream(await request.send());
    return Reply(response.statusCode,
        jsonDecode(response.body) as Map<String, dynamic>, response.body);
  }

  Future<String> register(String name, [String password = 'hunter2hunter']) async {
    final reply = await send('POST', 'api/register',
        json: {'username': name, 'password': password});
    expect(reply.status, 200, reason: reply.raw);
    return reply.body['token'] as String;
  }

  Future<String> manager(String name, String teamId) async {
    final token = await register(name);
    final reply = await send('POST', 'api/claim',
        token: token, json: {'teamId': teamId});
    expect(reply.status, 200, reason: reply.raw);
    return token;
  }

  Future<LeagueView> league(String token) async {
    final reply = await send('GET', 'api/sync', token: token);
    expect(reply.status, 200, reason: reply.raw);
    return LeagueView.fromJson(
        (reply.body['league'] as Map).cast<String, dynamic>());
  }
}

/// Everything that must survive a restart.
String fingerprint(League l) => jsonEncode({
      'world': l.worldMs,
      'season': l.season,
      'managed': l.managed.toList()..sort(),
      'view': publicLeague(l, 't0', const {}),
      'live': [
        for (final f in l.currentRound?.games ?? const <Fixture>[])
          f.data?.toJson()
      ],
    });

void main() {
  test('password hashing matches the published PBKDF2-SHA256 vectors', () {
    expect(pbkdf2('password', 'salt', 1),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    expect(pbkdf2('password', 'salt', 2),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    expect(pbkdf2('password', 'salt', 4096),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a');
  });

  group('accounts', () {
    late Harness h;
    setUp(() async => h = await Harness.start(failedLogins: 3));
    tearDown(() => h.stop());

    Future<Reply> login(String name, String password) => h.send(
        'POST', 'api/login',
        json: {'username': name, 'password': password});

    test('register, sign in and sign out', () async {
      final first = await h.register('alice');
      final again = await login('Alice', 'hunter2hunter');
      expect(again.status, 200);
      expect(again.body['token'], isNot(first));

      expect((await h.send('GET', 'api/me', token: first)).status, 200);
      await h.send('POST', 'api/logout', token: first);
      expect((await h.send('GET', 'api/me', token: first)).status, 401);
    });

    test('bad names, weak passwords and duplicates are refused', () async {
      await h.register('alice');
      for (final (name, password, status) in [
        ('ALICE', 'hunter2hunter', 409),
        ('al', 'hunter2hunter', 400),
        ("bob'; DROP TABLE accounts;--", 'hunter2hunter', 400),
        ('bob', 'short', 400),
      ]) {
        final reply = await h.send('POST', 'api/register',
            json: {'username': name, 'password': password});
        expect(reply.status, status, reason: name);
      }
    });

    test('passwords and session tokens are not stored as given', () async {
      final token = await h.register('alice', 'correct horse battery');
      final account = h.world.db.accountByName('alice')!;
      expect(account.passwordHash, isNot(contains('correct')));
      expect(h.world.db.accountForSession(token, 0), isNull);
      expect(h.world.db.accountForSession(tokenDigest(token), 0), isNotNull);
    });

    test('repeated wrong passwords are throttled', () async {
      await h.register('alice');
      for (var i = 0; i < 3; i++) {
        expect((await login('alice', 'wrong password $i')).status, 401);
      }
      expect((await login('alice', 'hunter2hunter')).status, 429);
    });

    test('an unknown name fails like a wrong password', () async {
      await h.register('alice');
      final unknown = await login('nobody', 'hunter2hunter');
      final wrong = await login('alice', 'not the password');
      expect(unknown.status, wrong.status);
      expect(unknown.raw, wrong.raw);
    });

    test('everything else needs a session', () async {
      for (final (method, path) in [
        ('GET', 'api/sync'),
        ('GET', 'api/teams'),
        ('PUT', 'api/plan'),
        ('POST', 'api/plan/tonight'),
        ('POST', 'api/scout/needs'),
        ('GET', 'api/games/s1-r0-g0'),
      ]) {
        expect((await h.send(method, path)).status, 401, reason: path);
        expect((await h.send(method, path, token: 'nonsense')).status, 401);
      }
    });
  });

  group('behind a tunnel', () {
    Future<Reply> join(Harness h, String name, String address) => h.send(
        'POST', 'api/register',
        headers: {'cf-connecting-ip': address},
        json: {'username': name, 'password': 'hunter2hunter'});

    test('each visitor has their own new-account limit', () async {
      final h = await Harness.start(behindCloudflare: true, registrations: 2);
      addTearDown(h.stop);
      expect((await join(h, 'alice', '203.0.113.1')).status, 200);
      expect((await join(h, 'bobby', '203.0.113.1')).status, 200);
      expect((await join(h, 'carol', '203.0.113.1')).status, 429);
      expect((await join(h, 'dave', '203.0.113.2')).status, 200);
    });

    test('without the setting, every visitor shares the connection limit',
        () async {
      final h = await Harness.start(registrations: 2);
      addTearDown(h.stop);
      expect((await join(h, 'alice', '203.0.113.1')).status, 200);
      expect((await join(h, 'bobby', '203.0.113.2')).status, 200);
      expect((await join(h, 'carol', '203.0.113.3')).status, 429);
    });
  });

  group('removing an account', () {
    late Database db;
    late WorldService world;
    setUp(() {
      db = Database.memory();
      world = WorldService.open(db, secret: 'remove', startingDraft: false);
    });
    tearDown(() => db.close());

    int account(String name) => db.createAccount(name, 'salt', 'hash', 1)!;

    test('signs them out, and the computer runs their club, also after a '
        'restart', () {
      final ben = account('ben'), amy = account('amy');
      final club = world.offerFor(ben).first;
      world.claim(ben, club);
      world.claim(amy, world.offerFor(amy).first);
      db.createSession('token', ben, 1 << 50);

      expect(world.removeAccount(ben), club);
      expect(db.accountById(ben), isNull);
      expect(db.accountForSession('token', 0), isNull);
      expect(db.managers().keys, isNot(contains(club)));
      expect(world.league.managed, isNot(contains(club)));
      expect(world.league.managed, hasLength(1));
      // The club can be offered to somebody new.
      expect(
          [for (var i = 0; i < 40; i++) ...world.offerFor(account('new$i'))],
          contains(club));

      final again = WorldService.open(db);
      expect(again.league.managed, world.league.managed);
      expect(again.league.team(club).operations.staff, isNotEmpty);
    });

    test('an account without a club just goes', () {
      final ben = account('ben');
      expect(world.removeAccount(ben), isNull);
      expect(db.accountById(ben), isNull);
      expect(db.accountsContaining('BEN'), isEmpty);
    });

    test('accounts are found by part of their name, in any case', () {
      account('IceSkater1');
      account('iceskater12');
      account('amy');
      expect(db.accountsContaining('iceskater'), hasLength(2));
      expect(db.accountsContaining('%'), isEmpty);
    });
  });

  group('franchise offers', () {
    late Database db;
    late WorldService world;
    setUp(() {
      db = Database.memory();
      world = WorldService.open(db, secret: 'offers', startingDraft: false);
    });
    tearDown(() => db.close());

    int account(String name) => db.createAccount(name, 'salt', 'hash', 1)!;

    test('three different clubs, which asking again cannot re-roll', () {
      final alice = account('alice');
      final offer = world.offerFor(alice);
      expect(offer.toSet(), hasLength(3));
      for (var i = 0; i < 20; i++) {
        expect(world.offerFor(alice), offer);
      }
    });

    test('offers are random, drawn from the whole league', () {
      final offers = [
        for (var i = 0; i < 60; i++) world.offerFor(account('user$i'))
      ];
      expect(offers.map((o) => o.join()).toSet().length, greaterThan(30));
      expect(offers.expand((o) => o).toSet().length, greaterThan(12));
    });

    test('a club someone else takes is swapped out, the others stay', () {
      final alice = account('alice'), bob = account('bob');
      final alices = world.offerFor(alice);
      db.saveOffer(bob, alices);
      world.claim(bob, alices[1]);
      final after = world.offerFor(alice);
      expect(after, hasLength(3));
      expect(after, containsAll([alices[0], alices[2]]));
      expect(after, isNot(contains(alices[1])));
    });

    test('nobody is ever offered a taken club', () {
      for (var i = 0; i < 16; i++) {
        final id = account('user$i');
        final offer = world.offerFor(id);
        expect(offer.any(world.league.managed.contains), isFalse);
        // The last few managers have fewer than three left to choose from.
        expect(offer, hasLength(i <= 13 ? 3 : 16 - i));
        world.claim(id, offer.first);
      }
      expect(world.league.managed, hasLength(16));
      expect(world.offerFor(account('late')), isEmpty);
    });

    test('only an offered club can be claimed', () {
      final alice = account('alice');
      final offer = world.offerFor(alice);
      final other = world.league.teams
          .map((t) => t.id)
          .firstWhere((id) => !offer.contains(id));
      expect(() => world.claim(alice, other), throwsArgumentError);
      expect(world.league.managed, isEmpty);
      world.claim(alice, offer.last);
      expect(world.league.managed, {offer.last});
    });
  });

  test('the app is sent only its own three offers', () async {
    final h = await Harness.start();
    h.world.shuffleClubs = (ids) => ids.shuffle();
    final alice = await h.register('alice');
    Future<List<Object?>> offered(String token) async => [
          for (final t in (await h.send('GET', 'api/teams', token: token))
              .body['teams'] as List)
            (t as Map)['id']
        ];

    final first = await offered(alice);
    expect(first, hasLength(3));
    expect(await offered(alice), first);
    // Signing in again does not change it either.
    final again = await h.send('POST', 'api/login',
        json: {'username': 'alice', 'password': 'hunter2hunter'});
    expect(await offered(again.body['token'] as String), first);
    await h.send('POST', 'api/claim',
        token: alice, json: {'teamId': first.first});
    expect(await offered(alice), isEmpty);
    await h.stop();
  });

  test('an older database gains offers and keeps its accounts', () {
    final folder = Directory.systemTemp.createTempSync('hockey_upgrade');
    final path = '${folder.path}/old.db';
    sqlite.sqlite3.open(path)
      ..execute('CREATE TABLE accounts (id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'username TEXT NOT NULL UNIQUE COLLATE NOCASE, salt TEXT NOT NULL, '
          'password_hash TEXT NOT NULL, iterations INTEGER NOT NULL, '
          'team_id TEXT UNIQUE)')
      ..execute("INSERT INTO accounts VALUES (1, 'veteran', 's', 'h', 1, 't4')")
      ..execute('PRAGMA user_version = 1')
      ..close();

    for (var opening = 0; opening < 2; opening++) {
      final db = Database.open(path);
      expect(db.accountByName('veteran')!.teamId, 't4');
      db.saveOffer(1, ['t1', 't2']);
      expect(db.offer(1), ['t1', 't2']);
      db.close();
    }
    folder.deleteSync(recursive: true);
  });

  group('clubs and orders', () {
    late Harness h;
    setUp(() async => h = await Harness.start());
    tearDown(() => h.stop());

    test('each club has one manager and each manager one club', () async {
      final alice = await h.manager('alice', 't0');
      final bob = await h.register('bob');
      expect((await h.send('GET', 'api/sync', token: bob)).status, 409);
      Future<Reply> claim(String token, String team) =>
          h.send('POST', 'api/claim', token: token, json: {'teamId': team});
      expect((await claim(bob, 't0')).status, 400);
      expect((await claim(alice, 't1')).status, 400);
      expect((await claim(bob, 'nope')).status, 400);
      expect((await claim(bob, 't1')).status, 200);
      expect((await h.league(alice)).managers, {'t0': 'alice', 't1': 'bob'});
    });

    test('simultaneous claims cannot give one manager two clubs', () async {
      final token = await h.register('greedy');
      final replies = await Future.wait([
        for (final team in ['t0', 't1', 't14', 't2'])
          h.send('POST', 'api/claim', token: token, json: {'teamId': team})
      ]);
      expect(replies.where((r) => r.status == 200), hasLength(1));
      expect(h.world.league.managed, hasLength(1));
    });

    test('a manager can only order their own club', () async {
      final alice = await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      final alicePlan = (await h.league(alice)).userTeam.plan;
      final before = h.world.league.team('t0').plan.toJson();

      final stolen = await h.send('PUT', 'api/plan', token: bob, json: {
        'plan': alicePlan.toJson(),
        'teamId': 't0',
        'team': 't0',
      });
      expect(stolen.status, 400);
      expect(h.world.league.team('t0').plan.toJson(), before);

      final own = alicePlan.copy()..tactics.pressure = 5;
      final saved = await h.send('PUT', 'api/plan',
          token: alice, json: {'plan': own.toJson()});
      expect(saved.status, 200, reason: saved.raw);
      expect((await h.league(alice)).userTeam.plan.tactics.pressure, 5);
    });

    test('lines for one game and team needs are checked like the rest',
        () async {
      final alice = await h.manager('alice', 't0');
      final good = (await h.league(alice)).userTeam.plan.toJson();
      Future<int> tonight(Object? json) async => (await h.send(
              'POST', 'api/plan/tonight',
              token: alice, json: json))
          .status;

      expect(await tonight({'plan': {...good, 'f': [[1, 2, 3]]}}), 400);
      expect(await tonight({'plan': 'hello'}), 400);
      expect(await tonight({'plan': good}), 200);
      expect(h.world.league.team('t0').tonight, isNotNull);
      expect(await tonight({'plan': null}), 200);
      expect(h.world.league.team('t0').tonight, isNull);

      Future<int> needs(Object? roles) async => (await h.send(
              'POST', 'api/scout/needs',
              token: alice, json: {'roles': roles}))
          .status;
      expect(await needs(['sharpshooter', 'nonsense']), 400);
      expect(await needs('sharpshooter'), 400);
      expect(await needs(['sharpshooter']), 200);
      expect(h.world.league.team('t0').operations.needs, {Role.sharpshooter});
      expect(await needs(['goalie']), 200);
      expect(h.world.league.team('t0').operations.needs, {Role.goalie});
    });

    test('responses hold nothing secret or belonging to a rival', () async {
      final alice = await h.manager('alice', 't0');
      await h.manager('bob', 't1');
      final reply = await h.send('GET', 'api/sync', token: alice);
      for (final secret in [
        'server-test', '"ratings"', '"assessment"', '"potential"',
        '"passwordHash"', '"password_hash"',
      ]) {
        expect(reply.raw, isNot(contains(secret)));
      }
      final teams = (reply.body['league'] as Map)['teams'] as List;
      expect(
          teams.where((t) => (t as Map).containsKey('plan')), hasLength(1));
    });

    test('malformed requests are refused and the server carries on', () async {
      final alice = await h.manager('alice', 't0');
      final good = (await h.league(alice)).userTeam.plan.toJson();
      Map<String, dynamic> damaged(String key, Object? value) =>
          {...good, 'tactics': {...good['tactics'] as Map, key: value}};

      Future<int> plan({Object? json, String? raw, String? type}) async =>
          (await h.send('PUT', 'api/plan',
                  token: alice, json: json, raw: raw, contentType: type))
              .status;

      expect(await plan(raw: '{not json'), 400);
      expect(await plan(raw: '[1,2]'), 400);
      expect(await plan(json: {'plan': 'hello'}), 400);
      expect(await plan(json: {'plan': {...good, 'f': [[1, 2, 3]]}}), 400);
      expect(await plan(json: {'plan': damaged('offense', 'cheat')}), 400);
      expect(await plan(json: {'plan': damaged('physicality', 50)}), 400);
      expect(await plan(json: {'plan': damaged('shadowLine', -3)}), 400);
      expect(await plan(raw: '"${'x' * 100000}"'), 413);
      expect(await plan(raw: '{}', type: 'text/plain'), 415);

      h.world.league.advanceTo(2 * hour);
      expect((await h.send('GET', 'api/sync', token: alice)).status, 200);
    });

    test('any manager can change the clock speed, outside development mode',
        () async {
      final alice = await h.manager('alice', 't0');
      final reply = await h.send('POST', 'api/dev/clock',
          token: alice, json: {'action': 'speed', 'speed': 60});
      expect(reply.status, 200, reason: reply.raw);
      expect(h.world.speed, 60);

      final bad = await h.send('POST', 'api/dev/clock',
          token: alice, json: {'action': 'speed', 'speed': 7});
      expect(bad.status, 400);
      expect(h.world.speed, 60);
    });

    test('the clock needs a signed-in manager', () async {
      final reply = await h.send('POST', 'api/dev/clock',
          json: {'action': 'speed', 'speed': 60});
      expect(reply.status, 401);
      expect(h.world.speed, 1);
    });

    test('a round can only be finished once it has started', () async {
      final alice = await h.manager('alice', 't0');
      final before = h.world.league.worldMs;
      final reply = await h.send('POST', 'api/dev/clock',
          token: alice, json: {'action': 'finishRound'});
      expect(reply.status, 409);
      expect(reply.body['error'], contains('Jump to faceoff'));
      expect(h.world.league.worldMs, before);
    });

    test('the debug details need a sign-in and hold nothing hidden', () async {
      final alice = await h.manager('alice', 't0');
      expect((await h.send('GET', 'api/debug/info')).status, 401);
      final info = await h.send('GET', 'api/debug/info', token: alice);
      expect(info.status, 200, reason: info.raw);
      expect(info.body['engineVersion'], engineVersion);
      expect(info.body.containsKey('revision'), isTrue);
      expect(info.raw.contains('hidden'), isFalse);
    });

    test('a password can be changed, which signs out every session', () async {
      final alice = await h.manager('alice', 't0');
      final login = await h.send('POST', 'api/login',
          json: {'username': 'alice', 'password': 'hunter2hunter'});
      final other = login.body['token'] as String;

      final wrong = await h.send('POST', 'api/account/password',
          token: alice, json: {'current': 'not-it-at-all', 'next': 'new-pass-1'});
      expect(wrong.status, 401);

      final short = await h.send('POST', 'api/account/password',
          token: alice, json: {'current': 'hunter2hunter', 'next': 'short'});
      expect(short.status, 400);

      final changed = await h.send('POST', 'api/account/password',
          token: alice,
          json: {'current': 'hunter2hunter', 'next': 'new-pass-1'});
      expect(changed.status, 200, reason: changed.raw);
      final fresh = changed.body['token'] as String;

      expect((await h.send('GET', 'api/me', token: alice)).status, 401);
      expect((await h.send('GET', 'api/me', token: other)).status, 401);
      expect((await h.send('GET', 'api/me', token: fresh)).status, 200);
      expect(
          (await h.send('POST', 'api/login',
                  json: {'username': 'alice', 'password': 'hunter2hunter'}))
              .status,
          401);
      expect(
          (await h.send('POST', 'api/login',
                  json: {'username': 'alice', 'password': 'new-pass-1'}))
              .status,
          200);
    });

    test('finished games can be fetched, unplayed ones cannot', () async {
      final alice = await h.manager('alice', 't0');
      expect((await h.send('GET', 'api/games/s1-r5-g0', token: alice)).status,
          404);
      h.world.league.advanceTo(2 * hour);
      final reply =
          await h.send('GET', 'api/games/s1-r0-g0', token: alice);
      expect(reply.status, 200);
      expect(MatchData.fromJson(reply.body).finished, isTrue);
    });
  });

  group('starting games', () {
    late Harness h;
    setUp(() async => h = await Harness.start());
    tearDown(() => h.stop());

    Future<Reply> play(String token, String round) =>
        h.send('POST', 'api/play', token: token, json: {'round': round});

    test('the game starts as soon as its manager asks', () async {
      final alice = await h.manager('alice', 't0');
      final key = (await h.league(alice)).roundKey;
      final reply = await play(alice, key);
      expect(reply.status, 200, reason: reply.raw);
      final sync = await h.send('GET', 'api/sync', token: alice);
      expect((sync.body['game'] as Map)['finished'], isFalse);
      expect((sync.body['game'] as Map)['elapsed'], 0);
      // A repeat of the same click starts nothing more.
      expect((await play(alice, key)).status, 400);
    });

    test('with two managers playing, both have to ask', () async {
      final alice = await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      final view = await h.league(alice);
      expect(view.playingManagers, {'t0', 't1'});
      expect((await play(alice, view.roundKey)).status, 200);
      expect((await h.league(bob)).ready, {'t0'});
      expect(h.world.league.currentRound!.opened, isFalse);
      expect((await play(bob, view.roundKey)).status, 200);
      expect(h.world.league.currentRound!.opened, isTrue);
      expect(
          h.world.league.currentRound!.games.where((f) => f.isLive).length, 1);
    });

    test('a manager cannot start games in another name', () async {
      final alice = await h.manager('alice', 't0');
      await h.manager('bob', 't1');
      final key = (await h.league(alice)).roundKey;
      await h.send('POST', 'api/play',
          token: alice, json: {'round': key, 'team': 't1', 'teamId': 't1'});
      expect(h.world.league.ready, {'t0'});
      expect((await play(alice, 'nonsense')).status, 400);
      expect(
          (await h.send('POST', 'api/play', token: alice, json: {})).status,
          400);
    });
  });

  group('contracts', () {
    late Harness h;
    setUp(() async => h = await Harness.start());
    tearDown(() => h.stop());

    Future<Reply> offer(String token, String player, Object? salary,
            Object? years) =>
        h.send('POST', 'api/contract/offer', token: token, json: {
          'playerId': player,
          'salary': salary,
          'years': years,
        });

    /// Someone in their last season whom the club has room to keep.
    Player candidate(Harness h) => h.world.league.team('t0').roster.firstWhere((p) =>
        validateOffer(
            h.world.league.team('t0'), p, p.asking!,
            h.world.league.config.salaryCap) ==
        null);

    test('a good offer is accepted and shows up for the manager', () async {
      final alice = await h.manager('alice', 't0');
      final player = candidate(h);
      final reply = await offer(
          alice, player.id, player.asking!.salary, player.asking!.years);
      expect(reply.status, 200, reason: reply.raw);
      expect(reply.body['accepted'], isTrue);
      final after = (await h.league(alice)).userTeam.player(player.id);
      expect(after.contract.extension, player.asking);
    });

    test('a lowball is refused and counted', () async {
      final alice = await h.manager('alice', 't0');
      final player = h.world.league
          .team('t0')
          .roster
          .where((p) => p.contract.unsigned)
          .reduce((a, b) => a.asking!.salary > b.asking!.salary ? a : b);
      final reply = await offer(alice, player.id, minSalary, 1);
      expect(reply.status, 200, reason: reply.raw);
      expect((reply.body['accepted'], reply.body['talksOver']), (false, false));
      // Neither what they want nor how patient they are is ever sent.
      final sync = await h.send('GET', 'api/sync', token: alice);
      expect(sync.raw, isNot(contains('asking')));
      expect(sync.raw, isNot(contains('patience')));
      expect(
          (await h.league(alice))
              .userTeam
              .player(player.id)
              .contract
              .rejections,
          2);
    });

    test('a manager can cut only their own players', () async {
      final alice = await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      final mine = (await h.league(alice))
          .userTeam
          .roster
          .reduce((a, b) => a.contract.salary >= b.contract.salary ? a : b);
      Future<int> cut(String token, Object? id, {Object? prospect}) async =>
          (await h.send('POST', 'api/contract/cut',
                  token: token,
                  json: {
                    'playerId': id,
                    'team': 't0',
                    if (prospect != null) 'prospectId': prospect,
                  }))
              .status;
      // The spot goes to a prospect in the same position, when there is one.
      final pick = (await h.league(alice))
          .userTeam
          .prospects
          .where((p) => sameGroup(p.position, mine.position))
          .firstOrNull;
      expect(await cut(bob, mine.id), 400);
      expect(await cut(alice, 5), 400);
      expect(await cut(alice, mine.id, prospect: pick?.id), 200);
      final team = (await h.league(bob)).team('t0');
      expect(team.maybePlayer(mine.id), isNull);
      expect(team.deadCap.single.name, mine.name);
    });

    test("nobody can deal with another club's players", () async {
      await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      final theirs = candidate(h);
      final reply = await h.send('POST', 'api/contract/offer', token: bob, json: {
        'playerId': theirs.id,
        'salary': theirs.asking!.salary,
        'years': theirs.asking!.years,
        'teamId': 't0',
        'team': 't0',
      });
      expect(reply.status, 400);
      final letGo = await h.send('POST', 'api/contract/letgo',
          token: bob, json: {'playerId': theirs.id, 'letGo': true});
      expect(letGo.status, 400);
      final real = h.world.league.team('t0').player(theirs.id).contract;
      expect((real.extension, real.letGo, real.rejections), (null, false, 0));
    });

    test('malformed contract requests are refused', () async {
      final alice = await h.manager('alice', 't0');
      final player = candidate(h);
      for (final (salary, years) in <(Object?, Object?)>[
        ('1000', 2),
        (1000.5, 2),
        (null, 2),
        (-5000, 2),
        (999999999, 2),
        (1000, 99),
        (1000, null),
      ]) {
        expect((await offer(alice, player.id, salary, years)).status, 400,
            reason: '$salary for $years');
      }
      final reply = await h.send('POST', 'api/contract/letgo',
          token: alice, json: {'playerId': player.id, 'letGo': 'yes'});
      expect(reply.status, 400);
    });

    test('contracts survive a restart', () async {
      final folder = Directory.systemTemp.createTempSync('hockey_money');
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var server = await Harness.start(db: db, clock: clock);
      final alice = await server.manager('alice', 't0');
      final player = candidate(server);
      final leaving = (await server.league(alice))
          .userTeam
          .roster
          .firstWhere((p) => p.contract.unsigned && p.id != player.id);
      final agreed = player.asking!;
      await server.send('POST', 'api/contract/offer', token: alice, json: {
        'playerId': player.id,
        'salary': player.asking!.salary,
        'years': player.asking!.years,
      });
      await server.send('POST', 'api/contract/letgo',
          token: alice, json: {'playerId': leaving.id, 'letGo': true});
      await server.stop();
      db.close();

      db = Database.open('${folder.path}/hockey.db');
      server = await Harness.start(db: db, clock: clock);
      final team = (await server.league(alice)).userTeam;
      expect(team.player(player.id).contract.extension, agreed);

      expect(team.player(leaving.id).contract.letGo, isTrue);
      await server.stop();
      db.close();
      folder.deleteSync(recursive: true);
    });
  });

  group('free agency', () {
    /// Plays out the season and lets re-signing close.
    void openMarket(Harness h) {
      final league = h.world.league;
      while (league.phase != SeasonPhase.freeAgency) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
    }

    /// A cheap bid this club has room for.
    (Player, ContractTerms) someBid(LeagueView view) {
      for (final p in view.freeAgents) {
        const terms = ContractTerms(775, 4);
        if (validateBid(view.userTeam, view.freeAgents, view.bids, p, terms,
                view.config.salaryCap) ==
            null) {
          return (p, terms);
        }
      }
      throw StateError('No bid is possible.');
    }

    Future<Reply> bid(Harness h, String token, String player, Object? salary,
            Object? years) =>
        h.send('POST', 'api/freeagent/bid', token: token, json: {
          'playerId': player,
          'salary': salary,
          'years': years,
        });

    test('bids are private, withdrawable and only for your own club',
        () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      openMarket(h);
      // The server's clock has to catch up with the world it was moved to.
      final view = await h.league(alice);
      expect(view.phase, SeasonPhase.freeAgency);
      final (player, terms) = someBid(view);

      final reply = await h.send('POST', 'api/freeagent/bid',
          token: alice,
          json: {
            'playerId': player.id,
            'salary': terms.salary,
            'years': terms.years,
            'team': 't1',
            'teamId': 't1',
          });
      expect(reply.status, 200, reason: reply.raw);
      expect((await h.league(alice)).bids, {player.id: terms});
      expect((await h.league(bob)).bids, isEmpty);
      expect(h.world.league.bids.keys, ['t0']);

      Future<Reply> withdraw(String token) => h.send(
          'POST', 'api/freeagent/withdraw',
          token: token, json: {'playerId': player.id});
      expect((await withdraw(bob)).status, 400);
      expect((await withdraw(alice)).status, 200);
      expect((await h.league(alice)).bids, isEmpty);

      for (final (salary, years) in <(Object?, Object?)>[
        ('1000', 2),
        (1000.5, 2),
        (-5000, 2),
        (999999999, 2),
        (1000, 99),
        (1000, null),
      ]) {
        expect((await bid(h, alice, player.id, salary, years)).status, 400,
            reason: '$salary for $years');
      }
      await h.stop();
    });

    test('there is nothing to bid on during the season', () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      final other = (await h.league(alice)).team('t1').roster.first;
      expect((await bid(h, alice, other.id, 1000, 1)).status, 400);
      await h.stop();
    });

    test('the market and bids survive a restart', () async {
      final folder = Directory.systemTemp.createTempSync('hockey_market');
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var server = await Harness.start(db: db, clock: clock, dev: true);
      final alice = await server.manager('alice', 't0');
      Future<void> pass(String action) async {
        final reply = await server.send('POST', 'api/dev/clock',
            token: alice, json: {'action': action});
        expect(reply.status, 200, reason: reply.raw);
      }

      var guard = 0;
      while (server.world.league.phase != SeasonPhase.freeAgency) {
        await pass('faceoff');
        // Some phases have no round in play, so there is nothing to finish.
        final finish = await server.send('POST', 'api/dev/clock',
            token: alice, json: {'action': 'finishRound'});
        expect(finish.status, anyOf(200, 409), reason: finish.raw);
        expect(++guard, lessThan(60));
      }
      final view = await server.league(alice);
      final (player, terms) = someBid(view);
      final reply =
          await bid(server, alice, player.id, terms.salary, terms.years);
      expect(reply.status, 200, reason: reply.raw);
      final before = [for (final p in view.freeAgents) p.id];
      await server.stop();
      db.close();

      db = Database.open('${folder.path}/hockey.db');
      server = await Harness.start(db: db, clock: clock);
      final after = await server.league(alice);
      expect(after.phase, SeasonPhase.freeAgency);
      expect([for (final p in after.freeAgents) p.id], before);
      expect(after.bids, {player.id: terms});

      // The only manager asks, so bidding closes and the season begins.
      final play = await server.send('POST', 'api/play',
          token: alice, json: {'round': after.roundKey});
      expect(play.status, 200, reason: play.raw);
      final next = await server.league(alice);
      expect((next.season, next.phase), (2, SeasonPhase.regular));
      expect(next.freeAgents, isEmpty);
      await server.stop();
      db.close();
      folder.deleteSync(recursive: true);
    });
  });

  group('trades and the club', () {
    /// A pair of players the rules let two clubs swap.
    (String, String) pair(LeagueView view, String other) {
      for (final a in view.userTeam.roster) {
        for (final b in view.team(other).roster) {
          if (a.position == b.position &&
              a.contract.salary == b.contract.salary) {
            return (a.id, b.id);
          }
        }
      }
      for (final a in view.userTeam.roster) {
        for (final b in view.team(other).roster) {
          if (a.position == b.position &&
              (a.contract.salary - b.contract.salary).abs() < 500) {
            return (a.id, b.id);
          }
        }
      }
      throw StateError('No pair.');
    }

    test('only the clubs involved can see or answer an offer', () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      final bob = await h.manager('bob', 't1');
      final carol = await h.manager('carol', 't14');
      final (give, get) = pair(await h.league(alice), 't1');
      final reply = await h.send('POST', 'api/trade/propose',
          token: alice,
          // Claiming to be someone else changes nothing.
          json: {
            'with': 't1',
            'give': [give],
            'get': [get],
            'team': 't14',
          });
      expect(reply.status, 200, reason: reply.raw);
      expect(reply.body['outcome'], 'waiting');

      final offer = (await h.league(bob)).tradeOffers.single;
      expect((offer.fromId, offer.toId), ('t0', 't1'));
      expect((await h.league(carol)).tradeOffers, isEmpty);

      Future<int> answer(String token) async => (await h.send(
              'POST', 'api/trade/answer',
              token: token, json: {'offerId': offer.id, 'accept': true}))
          .status;
      expect(await answer(carol), 400);
      expect(await answer(alice), 400);
      expect(
          (await h.send('POST', 'api/trade/cancel',
                  token: bob, json: {'offerId': offer.id}))
              .status,
          400);
      expect(await answer(bob), 200);
      expect((await h.league(alice)).userTeam.maybePlayer(get), isNotNull);
      await h.stop();
    });

    test('malformed trade, staff and facility requests are refused', () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      for (final (path, json) in <(String, Map<String, Object?>)>[
        ('api/trade/propose', {'with': 't1', 'give': 'x', 'get': []}),
        ('api/trade/propose', {'with': 't1', 'give': [1], 'get': [2]}),
        ('api/trade/propose', {'with': 5, 'give': [], 'get': []}),
        (
          'api/trade/propose',
          {'with': 't1', 'give': List.filled(500, 'a'), 'get': ['b']}
        ),
        ('api/trade/answer', {'offerId': 'o1', 'accept': 'yes'}),
        ('api/trade/answer', {'offerId': 'o1', 'accept': true}),
        ('api/staff/hire', {'candidateId': 'nobody'}),
        ('api/staff/dismiss', {'role': 'owner'}),
        ('api/staff/dismiss', {'role': 'coach'}),
        ('api/facility/upgrade', {'facility': 'casino'}),
        ('api/facility/upgrade', {}),
      ]) {
        final reply = await h.send('POST', path, token: alice, json: json);
        expect(reply.status, 400, reason: '$path $json ${reply.raw}');
      }
      expect(
          (await h.send('POST', 'api/facility/upgrade',
                  json: {'facility': 'arena'}))
              .status,
          401);
      await h.stop();
    });

    test('trades and spending survive a restart', () async {
      final folder = Directory.systemTemp.createTempSync('hockey_club');
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var server = await Harness.start(db: db, clock: clock);
      final alice = await server.manager('alice', 't0');
      var view = await server.league(alice);
      final coach =
          view.candidates.firstWhere((m) => m.role == StaffRole.coach);
      Future<Reply> post(String path, Object json) async {
        final reply =
            await server.send('POST', path, token: alice, json: json);
        expect(reply.status, 200, reason: reply.raw);
        return reply;
      }

      await post('api/staff/hire', {'candidateId': coach.id});
      await post('api/facility/upgrade', {'facility': 'medical'});

      // Find a trade the computer club will take.
      String? give, get;
      for (final a in view.userTeam.roster) {
        for (final b in view.team('t1').roster) {
          if (give != null || a.overall < b.overall + 6) continue;
          final reply = await server.send('POST', 'api/trade/propose',
              token: alice,
              json: {
                'with': 't1',
                'give': [a.id],
                'get': [b.id],
              });
          if (reply.body['outcome'] == 'done') (give, get) = (a.id, b.id);
        }
      }
      expect(give, isNotNull);
      await server.stop();
      db.close();

      db = Database.open('${folder.path}/hockey.db');
      server = await Harness.start(db: db, clock: clock);
      view = await server.league(alice);
      expect(view.userTeam.maybePlayer(get!), isNotNull);
      expect(view.userTeam.maybePlayer(give!), isNull);
      expect(view.userTeam.operations.staff[StaffRole.coach]?.id, coach.id);
      expect(view.userTeam.operations.level(Facility.medical), 2);
      expect(view.userTeam.operations.left,
          baseAllowance - coach.wage - upgradeCost(1));
      await server.stop();
      db.close();
      folder.deleteSync(recursive: true);
    });
  });

  group('scouting and the draft', () {
    test('a live draft over the web, with a restart part way', () async {
      final folder = Directory.systemTemp.createTempSync('hockey_draft');
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var server = await Harness.start(db: db, clock: clock, dev: true);
      final alice = await server.manager('alice', 't0');
      final bob = await server.manager('bob', 't1');

      Future<Reply> post(String token, String path, Object json) =>
          server.send('POST', path, token: token, json: json);
      Future<void> ok(String token, String path, Object json) async {
        final reply = await post(token, path, json);
        expect(reply.status, 200, reason: reply.raw);
      }

      final scout = (await server.league(alice)).scoutCandidates.first;
      await ok(alice, 'api/scout/hire', {'candidateId': scout.id});
      await ok(
          alice, 'api/scout/assign', {'scoutId': scout.id, 'task': 'prospects'});
      // Bob can neither move nor release somebody else's scout.
      expect(
          (await post(bob, 'api/scout/assign',
                  {'scoutId': scout.id, 'task': 'league'}))
              .status,
          400);
      expect(
          (await post(bob, 'api/scout/release', {'scoutId': scout.id}))
              .status,
          400);

      var guard = 0;
      while (server.world.league.phase != SeasonPhase.draft) {
        await ok(alice, 'api/dev/clock', {'action': 'faceoff'});
        // Some phases have no round in play, so there is nothing to finish.
        final finish = await post(alice, 'api/dev/clock', {'action': 'finishRound'});
        expect(finish.status, anyOf(200, 409), reason: finish.raw);
        expect(++guard, lessThan(60));
      }
      var view = await server.league(alice);
      expect(view.reports, isNotEmpty);
      expect((await server.league(bob)).reports, isEmpty);
      for (final p in view.draftClass) {
        // At most the middle of the club's own estimate.
        expect(p.player.overall, p.player.report?.mid ?? 0);
      }

      // Nobody picks before both have asked to start.
      final someone = view.draftClass.first.id;
      expect(
          (await post(alice, 'api/draft/pick', {'playerId': someone})).status,
          400);
      await ok(alice, 'api/play', {'round': view.roundKey});
      await ok(bob, 'api/play', {'round': view.roundKey});

      view = await server.league(alice);
      expect(view.drafting, isTrue);
      final turn = view.draft!.onClock!;
      final (token, other) = turn == 't0' ? (alice, bob) : (bob, alice);
      final choice = view.available.last.id;
      expect(
          (await post(other, 'api/draft/pick',
                  {'playerId': choice, 'team': turn, 'teamId': turn}))
              .status,
          400);
      await ok(token, 'api/draft/pick', {'playerId': choice});
      final made = (await server.league(alice)).draft!.picks.length;
      await server.stop();
      db.close();

      db = Database.open('${folder.path}/hockey.db');
      server = await Harness.start(db: db, clock: clock);
      view = await server.league(alice);
      expect(view.drafting, isTrue);
      expect(view.draft!.picks.length, made);
      expect(view.draft!.picks.map((p) => p.playerId), contains(choice));

      // Left alone, the clock runs out on each turn until it is over.
      guard = 0;
      while (server.world.league.phase == SeasonPhase.draft) {
        clock.pass(const Duration(seconds: 121));
        server.world.tick();
        expect(++guard, lessThan(12));
      }
      view = await server.league(token);
      expect(view.phase, SeasonPhase.offseason);
      // Three drafted, and three gained at the start of the season.
      expect(view.userTeam.prospects, hasLength(6));
      expect(view.userTeam.prospects.every((p) => p.overall > 0), isTrue);
      expect(view.draftClass, isEmpty);

      final mine = view.userTeam.prospects.first.id;
      expect(
          (await post(other, 'api/prospect/release', {'playerId': mine}))
              .status,
          400);
      await ok(token, 'api/prospect/release', {'playerId': mine});
      await server.stop();
      db.close();
      folder.deleteSync(recursive: true);
    });

    test('money in a trade is checked on the server', () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      final mine = h.world.league.team('t0').roster.first;
      final theirs = h.world.league.team('t1').roster.first;
      Future<Reply> offer(Object cash) => h.send('POST', 'api/trade/propose',
          token: alice,
          json: {
            'with': 't1',
            'give': [mine.id],
            'get': [theirs.id],
            'cashGive': cash,
          });
      expect((await offer('lots')).status, 400);
      expect((await offer(-5)).status, 400);
      expect((await offer(maxTradeCash + 1)).status, 400);
      await h.stop();
    });

    test('a club can ask its scouts about a player, or give one priority',
        () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      final target = h.world.league.team('t1').roster.first;
      Future<Reply> order(Object json) =>
          h.send('POST', 'api/scout/focus', token: alice, json: json);

      // Nobody to send yet.
      expect((await order({'playerId': target.id, 'mode': 'now'})).status, 400);

      final scout = (await h.league(alice)).scoutCandidates.first;
      final hired = await h.send('POST', 'api/scout/hire',
          token: alice, json: {'candidateId': scout.id});
      expect(hired.status, 200, reason: hired.raw);
      expect((await order({'playerId': target.id, 'mode': 'now'})).status, 200);
      expect((await order({'playerId': target.id, 'mode': 'now'})).status, 400);
      expect(
          (await order({'playerId': target.id, 'mode': 'priority'})).status, 200);
      expect(
          (await order({'playerId': target.id, 'mode': 'cancel'})).status, 200);

      expect((await order({'playerId': 'nobody', 'mode': 'now'})).status, 400);
      expect((await order({'playerId': target.id, 'mode': 'loud'})).status, 400);
      await h.stop();
    });

    test('malformed scouting and draft requests are refused', () async {
      final h = await Harness.start();
      final alice = await h.manager('alice', 't0');
      for (final (path, json) in <(String, Map<String, Object?>)>[
        ('api/scout/hire', {'candidateId': 5}),
        ('api/scout/assign', {'scoutId': 'x', 'task': 'north'}),
        ('api/scout/assign', {'scoutId': 'x', 'task': 99}),
        ('api/scout/release', {}),
        ('api/draft/pick', {'playerId': 'x'}),
        ('api/prospect/callup', {'playerId': 'x'}),
        ('api/prospect/release', {'playerId': null}),
      ]) {
        final reply = await h.send('POST', path, token: alice, json: json);
        expect(reply.status, 400, reason: '$path $json ${reply.raw}');
      }
      await h.stop();
    });
  });

  test('development mode skips to faceoff and finishes the round', () async {
    final h = await Harness.start(dev: true);
    final alice = await h.manager('alice', 't0');
    Future<void> clock(String action) async {
      final reply = await h.send('POST', 'api/dev/clock',
          token: alice, json: {'action': action});
      expect(reply.status, 200, reason: reply.raw);
    }

    await clock('faceoff');
    final live = await h.send('GET', 'api/sync', token: alice);
    expect((live.body['game'] as Map)['finished'], isFalse);
    await clock('finishRound');
    expect((await h.league(alice)).userTeam.record.gp, 1);
    await h.stop();
  });

  test('a new world begins with the starting draft', () {
    final world = WorldService.open(Database.memory(), secret: 'fresh');
    expect(world.league.phase, SeasonPhase.draft);
    expect(world.league.draft!.starting, isTrue);
    // It waits for its managers to start the league first.
    expect(world.league.launched, isFalse);
    expect(world.league.nextStartMs, isNull);
  });

  group('database', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('hockey_test'));
    tearDown(() => folder.deleteSync(recursive: true));

    test('a restart keeps a game that was started on demand', () async {
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var h = await Harness.start(db: db, clock: clock);
      final alice = await h.manager('alice', 't0');
      clock.pass(const Duration(seconds: 10));
      final key = (await h.league(alice)).roundKey;
      await h.send('POST', 'api/play', token: alice, json: {'round': key});
      clock.pass(const Duration(seconds: 25));
      h.world.tick();
      final before = fingerprint(h.world.league);
      expect(h.world.league.liveFixtureFor('t0'), isNotNull);
      // No final save, as after a crash.
      h.world.saveClock();
      await h.stop();
      db.close();
      db = Database.open('${folder.path}/hockey.db');
      h = await Harness.start(db: db, clock: clock);
      expect(fingerprint(h.world.league), before);
      await h.stop();
      db.close();
    });

    test('a restart restores the same world, even in mid-game', () async {
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      var h = await Harness.start(db: db, clock: clock);
      final alice = await h.manager('alice', 't0');

      Future<void> setPressure(int value) async {
        final plan = (await h.league(alice)).userTeam.plan
          ..tactics.pressure = value;
        final reply = await h.send('PUT', 'api/plan',
            token: alice, json: {'plan': plan.toJson()});
        expect(reply.status, 200, reason: reply.raw);
      }

      // Restarts at the start, in a first game, and in a fifth game.
      Future<void> restart() async {
        h.world.tick();
        final before = fingerprint(h.world.league);
        h.world.saveClock();
        await h.stop();
        db.close();
        db = Database.open('${folder.path}/hockey.db');
        h = await Harness.start(db: db, clock: clock);
        expect(fingerprint(h.world.league), before);
      }

      await restart();
      clock.pass(const Duration(minutes: 4));
      await setPressure(5);
      // Thirty seconds into the first game, with an order sent during it.
      clock.pass(const Duration(seconds: 90));
      await setPressure(2);
      await restart();
      expect(h.world.league.liveFixtureFor('t0'), isNotNull);

      for (var i = 0; i < 4; i++) {
        clock.pass(const Duration(hours: 24));
        h.world.tick();
      }
      await setPressure(1);
      await restart();
      expect(h.world.league.team('t0').record.gp, greaterThanOrEqualTo(4));
      // The session and the club survive too.
      expect((await h.league(alice)).userTeam.plan.tactics.pressure, 1);

      await h.stop();
      db.close();
    });

    test('an unclean stop keeps every order', () async {
      final clock = FakeClock();
      final db = Database.open('${folder.path}/hockey.db');
      final h = await Harness.start(db: db, clock: clock);
      final alice = await h.manager('alice', 't0');
      clock.pass(const Duration(minutes: 5, seconds: 30));
      final plan = (await h.league(alice)).userTeam.plan
        ..tactics.pressure = 4;
      await h.send('PUT', 'api/plan',
          token: alice, json: {'plan': plan.toJson()});
      clock.pass(const Duration(hours: 40));
      h.world.tick();
      final expected = fingerprint(h.world.league);
      // No final save: only what was already written is there.
      await h.stop();
      db.close();

      final again = Database.open('${folder.path}/hockey.db');
      final restored = WorldService.open(again, realNow: clock.call);
      expect(fingerprint(restored.league), expected);
      again.close();
    });

    test('time passes while the server is off', () {
      final clock = FakeClock();
      var db = Database.open('${folder.path}/hockey.db');
      WorldService.open(db, realNow: clock.call, startingDraft: false)
          .saveClock();
      db.close();

      clock.pass(const Duration(days: 85));
      db = Database.open('${folder.path}/hockey.db');
      final world = WorldService.open(db, realNow: clock.call);
      // At a day a game, a season takes about five weeks: two fit into 85 days.
      expect(world.league.season, 3);
      expect(world.league.champions, hasLength(2));
      // Last season's games are still on record.
      expect(db.result('s1-r0-g0'), isNotNull);
      final after = fingerprint(world.league);
      db.close();

      db = Database.open('${folder.path}/hockey.db');
      expect(fingerprint(WorldService.open(db, realNow: clock.call).league),
          after);
      db.close();
    });

    test('an older world is told about the updates on its first start only',
        () {
      final db = Database.open('${folder.path}/notices.db');
      final clock = FakeClock();
      WorldService.open(db, realNow: clock.call);
      // Saved the way an older server saved it: no record of announcements.
      final stored = db.loadWorld()!;
      final state = jsonDecode(stored.checkpoint) as Map<String, dynamic>
        ..remove('announced');
      db.saveCheckpoint(jsonEncode(state), stored.checkpointSeq, stored.engine);

      int notices(WorldService world) => world.league.news
          .where((n) => n.teamId == null && n.text.startsWith('Update '))
          .length;
      final first = WorldService.open(db, realNow: clock.call);
      expect(notices(first), greaterThan(0));
      final second = WorldService.open(db, realNow: clock.call);
      expect(notices(second), notices(first));
      db.close();
    });

    test('every new world gets its own long random secret', () {
      String make(String name) {
        final db = Database.open('${folder.path}/$name.db');
        WorldService.open(db);
        final secret = db.loadWorld()!.secret;
        db.close();
        return secret;
      }

      final a = make('a');
      expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(make('b'), isNot(a));
    });
  });
}
