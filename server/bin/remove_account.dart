// Removes accounts from the game for good. A club one of them runs is run by
// the computer from then on. The server must be stopped. From the server
// folder:
//
//   dart run bin/remove_account.dart --yes <user name> [<user name> ...]
//   dart run bin/remove_account.dart --yes --containing <text> --expect <count>
//
// --containing removes every account whose name contains the text, in any
// case, and only if there are exactly --expect of them. Add --data <folder> for
// a copy of the game. It cannot be undone, so back up the data first:
// tool/deploy.ps1 -RemoveAccounts or -RemoveAccountsContaining does both.
//
// Like everything that reads server/data, it prints only counts.
import 'dart:io';

import 'package:hockey_server/hockey_server.dart';

void main(List<String> args) {
  String? valueOf(String flag) {
    final i = args.indexOf(flag);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  if (!args.contains('--yes')) {
    _stop('This removes accounts for good. Add --yes if you mean it.', 64);
  }
  final containing = valueOf('--containing');
  final expect = int.tryParse(valueOf('--expect') ?? '');
  final names = <String>[];
  for (var i = 0; i < args.length; i++) {
    if (const ['--data', '--containing', '--expect'].contains(args[i])) {
      i++;
    } else if (!args[i].startsWith('--')) {
      names.add(args[i]);
    }
  }
  if ((containing == null) == names.isEmpty) {
    _stop('Name the accounts, or give --containing, but not both.', 64);
  }
  if (containing != null && (containing.trim().length < 3 || expect == null)) {
    _stop('--containing needs at least three letters and an --expect count.',
        64);
  }

  final root = File.fromUri(Platform.script).parent.parent;
  final folder = valueOf('--data') ?? '${root.path}/data';
  if (!File('$folder/hockey.db').existsSync()) {
    _stop('There is no game database in $folder.', 1);
  }
  // The server holds this lock for as long as it runs.
  final lock = File('$folder/server.lock').openSync(mode: FileMode.write);
  try {
    lock.lockSync();
  } on FileSystemException {
    _stop('The server is still running on $folder. Stop it first.', 1);
  }

  final db = Database.open('$folder/hockey.db');
  try {
    if (db.loadWorld() == null) _stop('There is no league in $folder.', 1);
    final accounts = containing != null
        ? db.accountsContaining(containing)
        : [
            for (final n in names)
              db.accountByName(n) ??
                  _stop('${names.length == 1 ? 'That account' : 'One of '
                      'those accounts'} does not exist. Nothing was changed.', 1)
          ];
    if (containing != null && accounts.length != expect) {
      _stop(
          '${accounts.length} accounts match, not $expect. Nothing was '
          'changed.',
          1);
    }
    // Catches up on the time the server was off, as the server would.
    final world = WorldService.open(db, log: stdout.writeln);
    var clubs = 0;
    for (final a in accounts) {
      if (world.removeAccount(a.id) != null) clubs++;
    }
    stdout.writeln('Removed ${accounts.length} '
        'account${accounts.length == 1 ? '' : 's'}. $clubs '
        'club${clubs == 1 ? ' is' : 's are'} run by the computer now.');
  } finally {
    db.close();
    lock.unlockSync();
    lock.closeSync();
  }
}

Never _stop(String why, int code) {
  stderr.writeln(why);
  exit(code);
}
