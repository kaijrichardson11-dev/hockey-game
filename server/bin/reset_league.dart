// Erases the league and keeps the accounts, so that everyone builds a club
// again in a new one. The server must be stopped. From the server folder:
//
//   dart run bin/reset_league.dart --yes [--data <folder>]
//
// It cannot be undone, so back up the data first. tool/deploy.ps1 -ResetLeague
// does both: it stops the server, backs up, resets and starts it again.
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

void main(List<String> args) {
  if (!args.contains('--yes')) {
    stderr.writeln('This erases the league for everyone. Add --yes if you '
        'mean it.');
    exit(64);
  }
  final flag = args.indexOf('--data');
  final root = File.fromUri(Platform.script).parent.parent;
  final folder = flag >= 0 && flag + 1 < args.length
      ? args[flag + 1]
      : '${root.path}/data';
  if (!File('$folder/hockey.db').existsSync()) {
    stderr.writeln('There is no game database in $folder.');
    exit(1);
  }
  // The server holds this lock for as long as it runs.
  final lock = File('$folder/server.lock').openSync(mode: FileMode.write);
  try {
    lock.lockSync();
  } on FileSystemException {
    stderr.writeln('The server is still running on $folder. Stop it first.');
    exit(1);
  }
  final db = sqlite3.open('$folder/hockey.db');
  int count(String table) =>
      db.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;
  db.execute('BEGIN IMMEDIATE');
  final orders = count('commands');
  final games = count('results');
  db.execute('DELETE FROM results');
  db.execute('DELETE FROM commands');
  db.execute('DELETE FROM world');
  db.execute("DELETE FROM sqlite_sequence WHERE name = 'commands'");
  db.execute('UPDATE accounts SET team_id = NULL, offer = NULL');
  db.execute('COMMIT');
  final accounts = count('accounts');
  db.close();
  lock.unlockSync();
  lock.closeSync();
  stdout.writeln('League erased: $orders orders and $games game results '
      'removed. $accounts accounts kept, none with a club. The server makes a '
      'new league when it starts.');
}
