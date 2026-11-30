// Runs the Hockey Dynasty server. From the server folder:
//   dart run bin/server.dart [--dev] [--port 8080] [--host 127.0.0.1]
//                            [--data <folder>] [--web <folder>]
//                            [--round-minutes 1440]  (new worlds only)
//                            [--behind-cloudflare]  (needs --host 127.0.0.1)
// The port defaults to the PORT environment variable, then 8080.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:hockey_core/engine.dart' show LeagueConfig;
import 'package:hockey_server/hockey_server.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_static/shelf_static.dart';

Future<void> main(List<String> args) async {
  String? option(String name) {
    final at = args.indexOf('--$name');
    return at >= 0 && at + 1 < args.length ? args[at + 1] : null;
  }

  final library = await Isolate.resolvePackageUri(
      Uri.parse('package:hockey_server/hockey_server.dart'));
  final root = File.fromUri(library!).parent.parent;
  final dataDir = Directory(option('data') ?? '${root.path}/data')
    ..createSync(recursive: true);
  final webDir = Directory(option('web') ?? '${root.parent.path}/build/web');
  final host = option('host') ?? '127.0.0.1';
  final port =
      int.parse(option('port') ?? Platform.environment['PORT'] ?? '8080');
  final dev = args.contains('--dev');
  final behindCloudflare = args.contains('--behind-cloudflare');
  if (behindCloudflare &&
      host != '127.0.0.1' &&
      host != 'localhost' &&
      host != '::1') {
    // Only a tunnel on this machine may be trusted to report visitor addresses.
    stderr.writeln('--behind-cloudflare needs --host 127.0.0.1.');
    exit(64);
  }

  // Two servers on one database would overwrite each other's world.
  final lock = File('${dataDir.path}/server.lock').openSync(mode: FileMode.write);
  try {
    lock.lockSync();
  } on FileSystemException {
    stderr.writeln('Another server is already using ${dataDir.path}.');
    exit(1);
  }

  final db = Database.open('${dataDir.path}/hockey.db');
  final roundMinutes = int.parse(option('round-minutes') ?? '1440');
  if (roundMinutes < 2) {
    stderr.writeln('--round-minutes must be at least 2.');
    exit(64);
  }
  final world = WorldService.open(db,
      config: LeagueConfig(roundIntervalMinutes: roundMinutes),
      log: stdout.writeln);
  final api = Api(world,
      config: ApiConfig(devMode: dev, behindCloudflare: behindCloudflare));

  final Handler? files = webDir.existsSync()
      ? createStaticHandler(webDir.path, defaultDocument: 'index.html')
      : null;
  Future<Response> handler(Request request) async {
    if (request.url.path.startsWith('api/')) return api.handle(request);
    if (files == null) {
      return Response.notFound('The web app has not been built.');
    }
    final response = await files(request);
    return response.change(headers: {
      'cache-control': 'no-cache',
      'x-content-type-options': 'nosniff',
      'x-frame-options': 'DENY',
    });
  }

  final server = await io.serve(handler, host, port);
  server.autoCompress = true;

  var closing = false;
  Never shutDown(int code) {
    closing = true;
    db.close();
    exit(code);
  }

  // The scheduler: the world moves on whether or not anyone is connected.
  Timer.periodic(const Duration(seconds: 1), (_) {
    if (closing) return;
    try {
      world.tick();
    } catch (error, stack) {
      // Memory and database may now disagree. Restarting reloads the last
      // consistent state.
      stderr.writeln('The world could not be advanced: $error\n$stack');
      shutDown(1);
    }
  });

  ProcessSignal.sigint.watch().listen((_) {
    stdout.writeln('Saving and stopping.');
    world.saveClock();
    shutDown(0);
  });

  stdout.writeln('Hockey Dynasty server on http://$host:${server.port}');
  stdout.writeln('Data: ${dataDir.path}');
  if (files == null) {
    stdout.writeln('No web app found. Build it with: flutter build web');
  }
  if (dev) {
    stdout.writeln('DEVELOPMENT MODE: any manager can move the world clock.');
  }
  if (host != '127.0.0.1' && host != 'localhost' && host != '::1') {
    stdout.writeln('WARNING: other machines can connect, and this server has '
        'no encryption. Passwords cross the network in plain text. Use it only '
        'on a network you trust, and never expose it to the internet.');
  }
}
