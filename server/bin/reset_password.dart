// Gives one or more accounts a new password, for whoever runs the server.
// Run from the server folder; the password is asked for, never typed into the
// command:
//   dart run bin/reset_password.dart <user name> [more names] [--data <folder>]
// The server can keep running. The accounts are signed out everywhere.
import 'dart:io';

import 'package:hockey_server/hockey_server.dart';

/// The same as a new account gets.
const _iterations = 210000;

String _ask(String prompt) {
  stdout.write(prompt);
  final hide = stdin.hasTerminal;
  if (hide) stdin.echoMode = false;
  try {
    return stdin.readLineSync() ?? '';
  } finally {
    if (hide) {
      stdin.echoMode = true;
      stdout.writeln();
    }
  }
}

Never _stop(String why) {
  stderr.writeln(why);
  exit(1);
}

void main(List<String> args) {
  final names = [...args];
  final root = File.fromUri(Platform.script).parent.parent;
  var folder = '${root.path}/data';
  final flag = names.indexOf('--data');
  if (flag >= 0) {
    if (flag + 1 >= names.length) _stop('--data needs a folder.');
    folder = names[flag + 1];
    names.removeRange(flag, flag + 2);
  }
  if (names.isEmpty) _stop('Name at least one account.');
  final file = File('$folder/hockey.db');
  if (!file.existsSync()) _stop('There is no game database in $folder.');

  final db = Database.open(file.path)..waitForWriters(5000);
  try {
    // Nothing changes unless every name is right.
    final accounts = [for (final name in names) db.accountByName(name)];
    final missing = [
      for (var i = 0; i < names.length; i++)
        if (accounts[i] == null) names[i]
    ];
    if (missing.isNotEmpty) {
      stderr.writeln('No account called ${missing.join(' or ')}. '
          'Nothing was changed.');
      exitCode = 1;
      return;
    }
    final who = [for (final a in accounts) a!.username].join(' and ');
    final password = _ask('New password for $who: ');
    if (password.length < 8 || password.length > 128) {
      stderr.writeln('A password needs 8 to 128 characters. '
          'Nothing was changed.');
      exitCode = 1;
      return;
    }
    if (_ask('Type it again: ') != password) {
      stderr.writeln('Those did not match. Nothing was changed.');
      exitCode = 1;
      return;
    }
    for (final account in accounts) {
      final salt = randomHex(16);
      db.setPassword(account!.id, salt,
          pbkdf2(password, salt, _iterations), _iterations);
      stdout.writeln('Password changed for ${account.username}.');
    }
  } finally {
    db.close();
  }
}
