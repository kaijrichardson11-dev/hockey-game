// The SQLite database: accounts, sessions, the saved world, stored orders and
// finished games.
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart' as sqlite;

const _schemaVersion = 2;

class Account {
  const Account({
    required this.id,
    required this.username,
    required this.salt,
    required this.passwordHash,
    required this.iterations,
    this.teamId,
  });

  final int id;
  final String username;
  final String salt;
  final String passwordHash;
  final int iterations;
  final String? teamId;
}

class StoredWorld {
  const StoredWorld({
    required this.secret,
    required this.engine,
    required this.checkpoint,
    required this.checkpointSeq,
    required this.worldMs,
    required this.realMs,
  });

  final String secret;
  final int engine;
  final String checkpoint;

  /// Orders after this one are not yet part of the checkpoint.
  final int checkpointSeq;

  /// The world clock, and the real time at which it read that.
  final int worldMs;
  final int realMs;
}

/// SQLite storage. All values go through bound parameters.
class Database {
  Database.open(String path) : _db = sqlite.sqlite3.open(path) {
    _setUp();
  }

  Database.memory() : _db = sqlite.sqlite3.openInMemory() {
    _setUp();
  }

  final sqlite.Database _db;

  void _setUp() {
    _db.execute('PRAGMA journal_mode = WAL');
    _db.execute('PRAGMA synchronous = FULL');
    _db.execute('PRAGMA foreign_keys = ON');
    final version =
        _db.select('PRAGMA user_version').first.values.first as int;
    if (version > _schemaVersion) {
      throw StateError('The database was made by a newer server.');
    }
    if (version == _schemaVersion) return;
    if (version == 1) {
      // Version 2 remembers which clubs each new manager is being offered.
      transaction(() {
        _db.execute('ALTER TABLE accounts ADD COLUMN offer TEXT');
        _db.execute('PRAGMA user_version = $_schemaVersion');
      });
      return;
    }
    transaction(() {
      for (final statement in const [
        '''CREATE TABLE world (
             id INTEGER PRIMARY KEY CHECK (id = 1),
             secret TEXT NOT NULL,
             engine INTEGER NOT NULL,
             checkpoint TEXT NOT NULL,
             checkpoint_seq INTEGER NOT NULL,
             world_ms INTEGER NOT NULL,
             real_ms INTEGER NOT NULL)''',
        '''CREATE TABLE commands (
             seq INTEGER PRIMARY KEY AUTOINCREMENT,
             season INTEGER NOT NULL,
             world_ms INTEGER NOT NULL,
             body TEXT NOT NULL)''',
        '''CREATE TABLE results (
             fixture_id TEXT PRIMARY KEY,
             season INTEGER NOT NULL,
             body TEXT NOT NULL)''',
        '''CREATE TABLE accounts (
             id INTEGER PRIMARY KEY AUTOINCREMENT,
             username TEXT NOT NULL UNIQUE COLLATE NOCASE,
             salt TEXT NOT NULL,
             password_hash TEXT NOT NULL,
             iterations INTEGER NOT NULL,
             team_id TEXT UNIQUE,
             offer TEXT)''',
        '''CREATE TABLE sessions (
             token_hash TEXT PRIMARY KEY,
             account_id INTEGER NOT NULL
               REFERENCES accounts(id) ON DELETE CASCADE,
             expires_ms INTEGER NOT NULL)''',
        'PRAGMA user_version = $_schemaVersion',
      ]) {
        _db.execute(statement);
      }
    });
  }

  void close() => _db.close();

  T transaction<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final value = body();
      _db.execute('COMMIT');
      return value;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // ------------------------------------------------------------------- world

  StoredWorld? loadWorld() {
    final rows = _db.select('SELECT * FROM world WHERE id = 1');
    if (rows.isEmpty) return null;
    final r = rows.first;
    return StoredWorld(
      secret: r['secret'] as String,
      engine: r['engine'] as int,
      checkpoint: r['checkpoint'] as String,
      checkpointSeq: r['checkpoint_seq'] as int,
      worldMs: r['world_ms'] as int,
      realMs: r['real_ms'] as int,
    );
  }

  void createWorld(StoredWorld w) => _db.execute(
        'INSERT INTO world VALUES (1, ?, ?, ?, ?, ?, ?)',
        [w.secret, w.engine, w.checkpoint, w.checkpointSeq, w.worldMs, w.realMs],
      );

  void saveCheckpoint(String checkpoint, int commandSeq, int engine) =>
      _db.execute(
        'UPDATE world SET checkpoint = ?, checkpoint_seq = ?, engine = ?',
        [checkpoint, commandSeq, engine],
      );

  void saveClock(int worldMs, int realMs) => _db.execute(
      'UPDATE world SET world_ms = ?, real_ms = ?', [worldMs, realMs]);

  int addCommand(int season, Map<String, dynamic> command) {
    _db.execute(
        'INSERT INTO commands (season, world_ms, body) VALUES (?, ?, ?)',
        [season, command['t'], jsonEncode(command)]);
    return _db.lastInsertRowId;
  }

  List<(int, Map<String, dynamic>)> commandsAfter(int seq) => [
        for (final r in _db.select(
            'SELECT seq, body FROM commands WHERE seq > ? ORDER BY seq', [seq]))
          (
            r['seq'] as int,
            jsonDecode(r['body'] as String) as Map<String, dynamic>
          )
      ];

  void saveResult(int season, String fixtureId, String body) => _db.execute(
        'INSERT OR REPLACE INTO results (fixture_id, season, body) '
        'VALUES (?, ?, ?)',
        [fixtureId, season, body],
      );

  String? result(String fixtureId) {
    final rows = _db
        .select('SELECT body FROM results WHERE fixture_id = ?', [fixtureId]);
    return rows.isEmpty ? null : rows.first['body'] as String;
  }

  // ---------------------------------------------------------------- accounts

  Account _account(sqlite.Row r) => Account(
        id: r['id'] as int,
        username: r['username'] as String,
        salt: r['salt'] as String,
        passwordHash: r['password_hash'] as String,
        iterations: r['iterations'] as int,
        teamId: r['team_id'] as String?,
      );

  Account? accountByName(String username) {
    final rows =
        _db.select('SELECT * FROM accounts WHERE username = ?', [username]);
    return rows.isEmpty ? null : _account(rows.first);
  }

  Account? accountById(int id) {
    final rows = _db.select('SELECT * FROM accounts WHERE id = ?', [id]);
    return rows.isEmpty ? null : _account(rows.first);
  }

  /// Returns null when the name is taken.
  int? createAccount(
      String username, String salt, String passwordHash, int iterations) {
    if (accountByName(username) != null) return null;
    _db.execute(
        'INSERT INTO accounts (username, salt, password_hash, iterations) '
        'VALUES (?, ?, ?, ?)',
        [username, salt, passwordHash, iterations]);
    return _db.lastInsertRowId;
  }

  /// Waits up to [milliseconds] for another program to finish writing.
  void waitForWriters(int milliseconds) =>
      _db.execute('PRAGMA busy_timeout = $milliseconds');

  /// Replaces an account's password and signs it out everywhere.
  void setPassword(
          int accountId, String salt, String passwordHash, int iterations) =>
      transaction(() {
        _db.execute(
            'UPDATE accounts SET salt = ?, password_hash = ?, iterations = ? '
            'WHERE id = ?',
            [salt, passwordHash, iterations, accountId]);
        _db.execute(
            'DELETE FROM sessions WHERE account_id = ?', [accountId]);
      });

  /// Every account whose name contains [text], in any case.
  List<Account> accountsContaining(String text) => [
        for (final r in _db.select(
            'SELECT * FROM accounts WHERE instr(lower(username), lower(?)) > 0 '
            'ORDER BY id',
            [text]))
          _account(r)
      ];

  /// Removes an account for good, which also signs it out everywhere.
  void deleteAccount(int accountId) =>
      _db.execute('DELETE FROM accounts WHERE id = ?', [accountId]);

  void assignTeam(int accountId, String teamId) => _db.execute(
      'UPDATE accounts SET team_id = ? WHERE id = ?', [teamId, accountId]);

  /// The clubs this account has been offered; empty before the first offer.
  List<String> offer(int accountId) {
    final rows =
        _db.select('SELECT offer FROM accounts WHERE id = ?', [accountId]);
    final text = rows.isEmpty ? null : rows.first['offer'] as String?;
    return text == null || text.isEmpty ? const [] : text.split(',');
  }

  void saveOffer(int accountId, List<String> teamIds) => _db.execute(
      'UPDATE accounts SET offer = ? WHERE id = ?',
      [teamIds.join(','), accountId]);

  /// Team id to the user name of its manager.
  Map<String, String> managers() => {
        for (final r in _db.select(
            'SELECT team_id, username FROM accounts WHERE team_id IS NOT NULL'))
          r['team_id'] as String: r['username'] as String
      };

  void createSession(String tokenHash, int accountId, int expiresMs) =>
      _db.execute('INSERT INTO sessions VALUES (?, ?, ?)',
          [tokenHash, accountId, expiresMs]);

  Account? accountForSession(String tokenHash, int nowMs) {
    final rows = _db.select(
        'SELECT a.* FROM accounts a JOIN sessions s ON s.account_id = a.id '
        'WHERE s.token_hash = ? AND s.expires_ms > ?',
        [tokenHash, nowMs]);
    return rows.isEmpty ? null : _account(rows.first);
  }

  void deleteSession(String tokenHash) =>
      _db.execute('DELETE FROM sessions WHERE token_hash = ?', [tokenHash]);

  void deleteExpiredSessions(int nowMs) =>
      _db.execute('DELETE FROM sessions WHERE expires_ms <= ?', [nowMs]);
}
