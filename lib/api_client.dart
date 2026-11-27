import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
  ApiClient(this.baseUrl, {http.Client? client})
      : _http = client ?? http.Client();

  final String baseUrl;
  final http.Client _http;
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
    final http.Response response;
    final Map<String, dynamic> data;
    try {
      response = await http.Response.fromStream(
              await _http.send(request))
          .timeout(const Duration(seconds: 20));
      data = jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(0, 'Cannot reach the server.');
    }
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode,
          data['error'] as String? ?? 'The server refused that request.');
    }
    return data;
  }
}
