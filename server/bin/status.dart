// Shows where a game is, without changing anything: its versions, the season,
// and whether it is safe to restart right now. It prints no account details.
// From the server folder:
//
//   dart run bin/status.dart [--data <folder>] [--json]
//
// It can run while the server does. tool/deploy.ps1 uses it too.
import 'dart:convert';
import 'dart:io';

import 'package:hockey_core/engine.dart'
    show SeasonPhase, engineVersion, latestGameUpdate;
import 'package:sqlite3/sqlite3.dart';

/// A game takes about a minute. A Start order this old has either played its
/// game out (which saves the world) or is still waiting for another manager.
const _gameOverAfterMs = 10 * 60 * 1000;

void main(List<String> args) {
  final flag = args.indexOf('--data');
  final root = File.fromUri(Platform.script).parent.parent;
  final folder = flag >= 0 && flag + 1 < args.length
      ? args[flag + 1]
      : '${root.path}/data';
  final file = File('$folder/hockey.db');
  if (!file.existsSync()) {
    stderr.writeln('There is no game database in $folder.');
    exit(1);
  }
  final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  final world = db
      .select('SELECT engine, checkpoint, checkpoint_seq, world_ms FROM world')
      .firstOrNull;
  if (world == null) {
    stderr.writeln('The database has no world yet.');
    exit(1);
  }
  // The save is only written between rounds, so it never has a game half done.
  final state = jsonDecode(world['checkpoint'] as String) as Map;
  final now = world['world_ms'] as int;
  final since = [
    for (final row in db.select(
        'SELECT world_ms, body FROM commands WHERE seq > ? ORDER BY seq',
        [world['checkpoint_seq']]))
      (
        body: jsonDecode(row['body'] as String) as Map,
        ageMs: now - (row['world_ms'] as int),
      )
  ];
  final orders = [for (final o in since) o.body['type'] as String];
  int count(String table) =>
      db.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;
  final accounts = count('accounts');
  final results = count('results');
  db.close();

  final phase = SeasonPhase.values.byName(state['phase'] as String);
  final rounds = state['rounds'] as List;
  final index = state['currentRound'] as int;
  final launched = state['launched'] as bool? ?? true;
  final nextMs = !launched
      ? null
      : phase.betweenSeasons
          ? state['nextSeasonStart'] as int
          : (rounds[index] as Map)['start'] as int;

  // A game may be on if someone pressed Start a moment ago, or a round's
  // deadline has passed since the last save.
  final justStarted = since
      .any((o) => o.body['type'] == 'play' && o.ageMs < _gameOverAfterMs);
  final overdue = !phase.betweenSeasons && nextMs != null && nextMs <= now;
  final safe = !justStarted && !overdue;

  // A club built, or given up, since the last save is only in the orders so far.
  final managed = <Object?>{...(state['managed'] as List)};
  for (final o in since) {
    switch (o.body['type']) {
      case 'claim':
        managed.add(o.body['team']);
      case 'leave':
        managed.remove(o.body['team']);
    }
  }
  final managers = managed.length;

  final report = {
    'savedEngine': world['engine'],
    'codeEngine': engineVersion,
    'noticesSent': state['announced'],
    'newestNotice': latestGameUpdate,
    'season': state['season'],
    'phase': phase.name,
    'launched': launched,
    'game': phase.betweenSeasons ? null : index + 1,
    'games': phase.betweenSeasons ? null : rounds.length,
    'managers': managers,
    'accounts': accounts,
    'results': results,
    'nextStartHours': nextMs == null
        ? null
        : double.parse(((nextMs - now) / 3600000).toStringAsFixed(2)),
    'ordersSinceSave': since.length,
    'safeToRestart': safe,
  };
  if (args.contains('--json')) {
    stdout.writeln(jsonEncode(report));
  } else {
    final where = !launched
        ? 'waiting for managers to press Start league'
        : phase.betweenSeasons
            ? phase.name
            : '${phase.name}, game ${index + 1} of ${rounds.length}';
    stdout.writeln('''
Season ${report['season']}: $where
Rules version:    saved ${report['savedEngine']}, code ${report['codeEngine']}
Update notices:   sent up to ${report['noticesSent']}, code has up to ${report['newestNotice']}
Managers:         ${report['managers']}   Accounts: $accounts   Stored results: $results
Next start:       ${report['nextStartHours'] == null ? 'nothing is counting down' : 'by itself in ${report['nextStartHours']} hours'}
Orders since save: ${orders.isEmpty ? 'none' : orders.join(', ')}
Safe to restart:  ${safe ? 'yes' : 'NO, a game may be on. Wait a few minutes.'}''');
  }
}
