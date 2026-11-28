import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hockey_dynasty/api_client.dart';
import 'package:hockey_dynasty/debug_log.dart';

void main() {
  test('keeps only the newest entries', () {
    final log = DebugLog(capacity: 3);
    for (var i = 0; i < 5; i++) {
      log.add(LogEntry(LogKind.request, 'GET step$i', status: 200, ms: i));
    }
    expect(log.entries.map((e) => e.summary),
        ['GET step2', 'GET step3', 'GET step4']);
  });

  test('a request is a problem only when it did not succeed', () {
    expect(
        LogEntry(LogKind.request, 'GET me', status: 200, ms: 3).isProblem,
        isFalse);
    expect(LogEntry(LogKind.request, 'POST login', status: 401).isProblem,
        isTrue);
    expect(LogEntry(LogKind.request, 'GET sync', status: 0).isProblem, isTrue);
    expect(LogEntry(LogKind.layout, 'A RenderFlex overflowed').isProblem,
        isTrue);
  });

  test('the report lists recent entries oldest first and can be shortened', () {
    final log = DebugLog();
    log.add(LogEntry(LogKind.request, 'POST account/password', status: 401,
        ms: 40));
    log.add(LogEntry(LogKind.layout, 'A RenderFlex overflowed by 4 pixels'));
    final lines = log.report().split('\n');
    expect(lines, hasLength(2));
    expect(lines.first, contains('POST account/password'));
    expect(lines.last, contains('overflowed'));
    expect(log.report(limit: 1).split('\n'), hasLength(1));
  });

  test('calls are logged without their bodies, and routine polls are skipped',
      () async {
    final log = DebugLog();
    final client = ApiClient('http://test',
        log: log,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/sync')) {
            return http.Response('{"rev":"1"}', 200);
          }
          return http.Response('{"error":"Nope."}', 401);
        }));

    await client.get('sync?rev=1');
    expect(log.entries, isEmpty);

    await expectLater(
        client.post('account/password',
            {'current': 'secret-one', 'next': 'secret-two'}),
        throwsA(isA<ApiException>()));
    expect(log.entries.single.summary, 'POST account/password - Nope.');
    expect(log.entries.single.status, 401);
    expect(log.report(), isNot(contains('secret')));
  });
}
