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
import '_helpers/timers.dart';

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

  /// How long a silent better candidate is given, once the worse one has
  /// answered after [first]; and how long the whole search took.
  Future<(Duration, Duration)> graceAfter(
    Duration first, {
    required Duration grace,
  }) async {
    final (better, worse) = await pair(null, first);
    final asked = <Duration>[];
    final watch = Stopwatch()..start();
    // The others are timeouts, longer than any grace here, or the 25 ms of dart:io between two addresses.
    bool isGrace(Duration wait) =>
        wait >= const Duration(milliseconds: 50) && wait <= grace;
    final picked = await notingTimers(
      () => plex.account.findConnection(_resource(better, worse), grace: grace),
      asked: asked,
      skip: isGrace,
    );
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    return (asked.singleWhere(isGrace), watch.elapsed);
  }

  const first = Duration(milliseconds: 80);

  test('a silent better candidate gets as long as the first answer took, '
      'even with a longer grace', () async {
    const grace = Duration(seconds: 8);
    final (wait, total) = await graceAfter(first, grace: grace);
    expect(wait, greaterThanOrEqualTo(first));
    expect(wait, lessThanOrEqualTo(total));
  });

  test('the grace is the most it gets', () async {
    const grace = Duration(milliseconds: 60);
    final (wait, _) = await graceAfter(first, grace: grace);
    expect(wait, grace);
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

  test('without a grace, the better candidate is waited for until the '
      'timeout', () async {
    final (better, worse) = await pair(null, Duration.zero);
    const timeout = Duration(milliseconds: 150);
    final watch = Stopwatch()..start();
    final picked = await plex.account.findConnection(
      _resource(better, worse),
      timeout: timeout,
      grace: null,
    );
    expect(picked!.uri, 'http://127.0.0.1:${worse.port}');
    expect(watch.elapsed, greaterThanOrEqualTo(timeout * 0.9));
  });

  test('connectToResource passes its grace on', () async {
    final (better, worse) = await pair(null, Duration.zero);
    const grace = Duration(milliseconds: 40);
    final asked = <Duration>[];
    final picked = await notingTimers(
      () => plex.connectToResource(
        _resource(better, worse),
        grace: grace,
        verifyToken: false,
      ),
      asked: asked,
    );
    expect(picked.uri, 'http://127.0.0.1:${worse.port}');
    expect(plex.baseUrl, 'http://127.0.0.1:${worse.port}');
    expect(asked, contains(grace));
  });
}
