// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

// findConnection's grace against real local servers: once a worse
// address has answered, a better-ranked one gets as long again as that
// answer took, at least 50 ms and at most the grace — a silent one no
// longer costs the whole timeout.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

/// A server that answers `/identity` for `machine-1` after [delay], or
/// never when [delay] is `null`.
Future<HttpServer> _serve(Duration? delay) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    if (delay == null) return; // accepts and stays silent
    await Future<void>.delayed(delay);
    req.response.headers.contentType = ContentType.json;
    req.response.write(
      jsonEncode({
        'MediaContainer': {'machineIdentifier': 'machine-1'},
      }),
    );
    await req.response.close();
  });
  return server;
}

Map<String, Object?> _conn(HttpServer server, {required bool local}) => {
  'protocol': 'http',
  'address': '127.0.0.1',
  'port': server.port,
  'uri': 'http://127.0.0.1:${server.port}',
  'local': local,
};

PlexResource _resource(HttpServer better, HttpServer worse) =>
    PlexResource.fromJson({
      'name': 'Home',
      'clientIdentifier': 'machine-1',
      'provides': 'server',
      'accessToken': 'server-token',
      'owned': true,
      'connections': [_conn(worse, local: false), _conn(better, local: true)],
    });

void main() {
  final servers = <HttpServer>[];
  late PlexClient plex;

  setUp(() => plex = PlexClient(credentials: testCredentials));

  tearDown(() async {
    plex.close();
    for (final s in servers) {
      await s.close(force: true);
    }
    servers.clear();
  });

  Future<(HttpServer, HttpServer)> pair(
    Duration? better,
    Duration? worse,
  ) async {
    final b = await _serve(better);
    final w = await _serve(worse);
    servers.addAll([b, w]);
    return (b, w);
  }

  test('a silent better candidate costs about the first answer, not the '
      'timeout', () async {
    final (better, worse) = await pair(null, Duration.zero);
    final watch = Stopwatch()..start();
    // The default timeout, 10 s, and the default grace, 400 ms: the
    // worse candidate answers at once, so the wait is the 50 ms floor.
    final picked = await plex.account.findConnection(_resource(better, worse));
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    // Far from both: a busy machine is not a failure, a wait for the
    // timeout is.
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('a better candidate gets as long as the first answer took', () async {
    final (better, worse) = await pair(
      const Duration(milliseconds: 1200),
      const Duration(milliseconds: 1000),
    );
    final picked = await plex.account.findConnection(
      _resource(better, worse),
      grace: const Duration(seconds: 2),
    );
    expect(picked!.uri, 'http://127.0.0.1:${better.port}');
    expect(picked.kind, PlexConnectionKind.local);
  });

  test('but no longer, even with a longer grace', () async {
    final (better, worse) = await pair(null, const Duration(milliseconds: 100));
    final watch = Stopwatch()..start();
    final picked = await plex.account.findConnection(
      _resource(better, worse),
      grace: const Duration(seconds: 8),
    );
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    // About 200 ms, not the 8 s of the grace.
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  // In process, without sockets: the 15 ms timer is due before the 50 ms one
  // however busy the machine is.
  test('and at least 50 ms after a fast first answer', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'better.test') {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      return http.Response(
        '{"MediaContainer":{"machineIdentifier":"machine-1"}}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final plex = PlexClient(credentials: testCredentials, httpClient: client);
    addTearDown(plex.close);
    Map<String, Object?> conn(String host, {required bool local}) => {
      'protocol': 'http',
      'address': host,
      'port': 32400,
      'uri': 'http://$host:32400',
      'local': local,
    };
    final picked = await plex.account.findConnection(
      PlexResource.fromJson({
        'name': 'Home',
        'clientIdentifier': 'machine-1',
        'provides': 'server',
        'owned': true,
        'connections': [
          conn('worse.test', local: false),
          conn('better.test', local: true),
        ],
      }),
      grace: const Duration(seconds: 2),
    );
    expect(picked!.uri, 'http://better.test:32400');
  });

  test('the grace is the most a better candidate gets', () async {
    final (better, worse) = await pair(null, const Duration(seconds: 2));
    final watch = Stopwatch()..start();
    final picked = await plex.account.findConnection(
      _resource(better, worse),
      grace: const Duration(milliseconds: 100),
    );
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    // 2 s for the first answer, then the 100 ms grace, not 2 s more.
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 3500)));
  });

  test('without a grace, the better candidate is waited for until the '
      'timeout', () async {
    final (better, worse) = await pair(null, Duration.zero);
    final watch = Stopwatch()..start();
    final picked = await plex.account.findConnection(
      _resource(better, worse),
      timeout: const Duration(milliseconds: 600),
      grace: null,
    );
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    expect(
      watch.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 550)),
    );
  });

  test('connectToResource passes its grace on', () async {
    final (better, worse) = await pair(null, Duration.zero);
    final watch = Stopwatch()..start();
    final picked = await plex.connectToResource(
      _resource(better, worse),
      grace: const Duration(milliseconds: 50),
      verifyToken: false,
    );
    expect(picked.uri, 'http://127.0.0.1:${worse.port}');
    expect(plex.baseUrl, 'http://127.0.0.1:${worse.port}');
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });
}
