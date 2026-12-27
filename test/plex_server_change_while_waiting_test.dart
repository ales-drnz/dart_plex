library;

import 'dart:async';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

/// A server that changes while a request waits to be sent again must not
/// send it to the old one without its token: the old server refuses it, and
/// the app takes the 401 for a session that ended.
void main() {
  const credentials = PlexCredentials(
    clientIdentifier: 'a',
    product: 'b',
    version: '1',
    device: 'd',
    deviceName: 'c',
    platform: 'l',
  );

  test('connect() during the wait before another attempt', () async {
    final sent = <http.BaseRequest>[];
    final client = PlexClient(
      credentials: credentials,
      retryPolicy: const PlexRetryPolicy(
        initialDelay: Duration(milliseconds: 1),
      ),
      httpClient: MockClient((req) async {
        sent.add(req);
        if (sent.length > 1) return http.Response('', 401);
        return http.Response('', 503, headers: {'retry-after': '1'});
      }),
    );
    client.connect('http://old:1');
    //j:client.setSession(token: 'secret', userId: 'u');
    client.setToken('secret');
    final answer = client.request<Object?>('/x');
    Timer(
      const Duration(milliseconds: 50),
      () => client.connect('http://new:1'),
    );
    final watch = Stopwatch()..start();
    await expectLater(
      answer,
      throwsA(
        isA<PlexException>().having((e) => e.statusCode, 'statusCode', 503),
      ),
    );
    expect(sent, hasLength(1));
    // One wait, not one more for each attempt left.
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 1800)));
  });

  test('connect() while the token is being renewed', () async {
    final sent = <http.BaseRequest>[];
    late final PlexClient client;
    client = PlexClient(
      credentials: credentials,
      tokenRenewer: (_) async {
        client.connect('http://new:1');
        return 'fresh';
      },
      httpClient: MockClient((req) async {
        sent.add(req);
        return http.Response('', 401);
      }),
    );
    client.connect('http://old:1');
    client.setToken('secret');
    await expectLater(
      client.request<Object?>('/x'),
      throwsA(isA<PlexException>()),
    );
    expect(sent, hasLength(1));
  });
}
