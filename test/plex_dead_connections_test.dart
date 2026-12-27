// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A phone that moves from Wi-Fi to the mobile network: the connections
/// left open go silent, and new ones work. Only the first request pays.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

void main() {
  test('after a timeout the other idle connections are not tried', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <Socket>[];
    final silent = <Socket>{};
    final together = Completer<void>();
    var asked = 0;
    server.listen((socket) {
      sockets.add(socket);
      socket.listen(
        (_) async {
          if (silent.contains(socket)) return;
          // The first three wait for each other, to open a connection each.
          if (++asked == 3) together.complete();
          await together.future;
          socket.write('HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n');
        },
        onError: (Object _) {},
        onDone: socket.destroy,
      );
      socket.done.ignore();
    });
    final connection = PlexConnection(
      credentials: _credentials,
      connectTimeout: const Duration(milliseconds: 200),
      receiveTimeout: const Duration(milliseconds: 200),
      baseUrl: 'http://127.0.0.1:${server.port}',
    );
    addTearDown(() async {
      connection.close();
      for (final socket in sockets) {
        socket.destroy();
      }
      await server.close();
    });

    await Future.wait([
      for (var i = 0; i < 3; i++) connection.request<void>('/$i'),
    ]);
    expect(sockets, hasLength(3));
    silent.addAll(sockets);

    await expectLater(
      connection.request<void>('/a'),
      throwsA(
        isA<PlexException>().having(
          (e) => e.type,
          'type',
          PlexErrorType.timeout,
        ),
      ),
    );
    await connection.request<void>('/b');
    await connection.request<void>('/c');
    // The new connection stays open for the next request.
    expect(sockets, hasLength(4));
  });
}
