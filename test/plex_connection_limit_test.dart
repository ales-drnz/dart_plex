// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// `maxConnectionsPerHost`: a burst of requests shares the sockets it
/// allows instead of opening one each.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:dart_plex/src/plex_connection.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  late HttpServer server;
  late Set<int> ports;

  setUp(() async {
    ports = {};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      ports.add(req.connectionInfo!.remotePort);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      req.response
        ..headers.contentType = ContentType.json
        ..write('{}');
      await req.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  Future<void> burst(PlexConnection connection) => Future.wait([
    for (var i = 0; i < 20; i++) connection.request<Object?>('/x$i'),
  ]);

  test('a cap of 2 serves a burst of 20 over 2 sockets', () async {
    final connection = PlexConnection(
      credentials: testCredentials,
      maxConnectionsPerHost: 2,
    )..baseUrl = 'http://127.0.0.1:${server.port}';
    addTearDown(connection.close);
    await burst(connection);
    expect(ports, hasLength(2));
  });

  test('without a cap each request of the burst has its own socket', () async {
    final connection = PlexConnection(credentials: testCredentials)
      ..baseUrl = 'http://127.0.0.1:${server.port}';
    addTearDown(connection.close);
    await burst(connection);
    expect(ports, hasLength(20));
  });
}
