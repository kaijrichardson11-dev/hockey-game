import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'debug_log.dart';

/// Where the server is. The web app is served by the server itself, so by
/// default it talks to wherever it was loaded from. Override with
/// `--dart-define=SERVER_URL=http://host:port`.
String defaultServerUrl() {
  const configured = String.fromEnvironment('SERVER_URL');
  if (configured.isNotEmpty) return configured;
  return kIsWeb ? Uri.base.origin : 'http://127.0.0.1:8080';
}

class ApiException implements Exception {
  ApiException(this.status, this.message);

  /// Zero when the server could not be reached.
  final int status;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.baseUrl, {http.Client? client, DebugLog? log})
      : _http = client ?? http.Client(),
        _log = log ?? appLog;

  final String baseUrl;
  final http.Client _http;
  final DebugLog _log;
  String? token;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(String path, [Object body = const {}]) =>
      _send('POST', path, body);

  Future<Map<String, dynamic>> put(String path, Object body) =>
      _send('PUT', path, body);

  Future<Map<String, dynamic>> _send(String method, String path,
      [Object? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl/api/$path'));
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final clock = Stopwatch()..start();
    final http.Response response;
    final Map<String, dynamic> data;
    try {
      response = await http.Response.fromStream(
              await _http.send(request))
          .timeout(const Duration(seconds: 20));
      data = jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } catch (_) {
      _record(method, path, 0, clock, 'Cannot reach the server.');
      throw ApiException(0, 'Cannot reach the server.');
    }
    if (response.statusCode != 200) {
      final message = data['error'] as String? ?? 'The server refused that request.';
      _record(method, path, response.statusCode, clock, message);
      throw ApiException(response.statusCode, message);
    }
    _record(method, path, 200, clock, null);
    return data;
  }

  /// Logs a call by its method, path and timing. Bodies are never logged, so
  /// passwords stay out. Routine successful polls are left out to keep the
  /// log readable.
  void _record(String method, String path, int status, Stopwatch clock,
      String? problem) {
    final route = path.split('?').first;
    if (problem == null && route == 'sync') return;
    _log.add(LogEntry(LogKind.request,
        '$method $route${problem == null ? '' : ' - $problem'}',
        status: status, ms: clock.elapsedMilliseconds));
  }
}
