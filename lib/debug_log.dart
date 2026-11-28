import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// What a log entry is about.
enum LogKind {
  /// A call to the server. [LogEntry.status] says how it went.
  request,

  /// Something drawn larger than the space it was given.
  layout,

  /// Any other uncaught error.
  error,
}

class LogEntry {
  LogEntry(this.kind, this.summary, {this.status, this.ms})
      : at = DateTime.now();

  final LogKind kind;
  final String summary;

  /// The HTTP status for a request. Zero when the server could not be reached.
  final int? status;

  /// How long a request took, in milliseconds.
  final int? ms;
  final DateTime at;

  bool get isProblem => kind != LogKind.request || status != 200;
}

/// The latest things that happened in this app: calls to the server and how
/// long they took, and errors, including layout problems. Kept in memory only,
/// and never includes passwords or sign-in tokens.
class DebugLog extends ChangeNotifier {
  DebugLog({this.capacity = 300});

  final int capacity;
  final List<LogEntry> _entries = [];

  /// Oldest first.
  List<LogEntry> get entries => List.unmodifiable(_entries);

  void add(LogEntry entry) {
    _entries.add(entry);
    if (_entries.length > capacity) _entries.removeAt(0);
    // Errors can arrive in the middle of a frame, so tell listeners afterwards.
    scheduleMicrotask(notifyListeners);
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }

  /// Plain text of the latest [limit] entries, oldest first, for a bug report.
  String report({int limit = 80}) {
    final recent = _entries.length > limit
        ? _entries.sublist(_entries.length - limit)
        : _entries;
    return [
      for (final e in recent)
        [
          clockTime(e.at),
          e.kind.name,
          if (e.status != null) '${e.status}',
          if (e.ms != null) '${e.ms}ms',
          e.summary,
        ].join(' '),
    ].join('\n');
  }

  /// Hours, minutes and seconds, as the log shows them.
  static String clockTime(DateTime t) =>
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

  static String _two(int n) => n.toString().padLeft(2, '0');
}

/// The log the app writes to.
final DebugLog appLog = DebugLog();

/// Sends uncaught errors, layout problems included, to [appLog]. Flutter only
/// reports layout overflows in debug builds, so a release build will not show
/// them.
void installErrorLogging() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    final kind = text.contains('overflowed') ? LogKind.layout : LogKind.error;
    appLog.add(LogEntry(kind, _firstLine(text)));
    (previous ?? FlutterError.presentError)(details);
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    appLog.add(LogEntry(LogKind.error, _firstLine('$error')));
    // Not handled here: the framework still reports it as before.
    return false;
  };
}

String _firstLine(String text) {
  final line = text.split('\n').first.trim();
  return line.length > 200 ? '${line.substring(0, 200)}...' : line;
}
