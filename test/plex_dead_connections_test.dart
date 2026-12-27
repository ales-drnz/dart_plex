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
  /// A server whose first [count] connections, one for each of [count]
  /// requests, are open and mute from now on, and a client of it. With
  /// [halfway] they still send the headers of an answer.
  Future<(PlexConnection, List<Socket>)> mute(
    int count, {
    bool halfway = false,
  }) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <Socket>[];
    final silent = <Socket>{};
    final together = Completer<void>();
    var asked = 0;
    server.listen((socket) {
      sockets.add(socket);
      socket.listen(
        (_) async {
          if (silent.contains(socket)) {
            if (halfway) {
              socket.write('HTTP/1.1 200 OK\r\nContent-Length: 9\r\n\r\n');
            }
            return;
          }
          // They wait for each other, to open a connection each.
          if (++asked == count) together.complete();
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
      for (var i = 0; i < count; i++) connection.request<void>('/$i'),
    ]);
    expect(sockets, hasLength(count));
    silent.addAll(sockets);
    return (connection, sockets);
  }

  final timesOut = throwsA(
    isA<PlexException>().having((e) => e.type, 'type', PlexErrorType.timeout),
  );

  test('after a timeout the other idle connections are not tried', () async {
    final (connection, sockets) = await mute(3);
    await expectLater(connection.request<void>('/a'), timesOut);
    await connection.request<void>('/b');
    await connection.request<void>('/c');
    // The new connection stays open for the next request.
    expect(sockets, hasLength(4));
  });

  test('nor when several requests time out together', () async {
    final (connection, sockets) = await mute(8);
    await Future.wait([
      for (var i = 0; i < 3; i++)
        expectLater(connection.request<void>('/a$i'), timesOut),
    ]);
    await connection.request<void>('/b');
    await connection.request<void>('/c');
    expect(sockets, hasLength(9));
  });

  test('nor after a body that stops halfway', () async {
    final (connection, sockets) = await mute(3, halfway: true);
    await expectLater(connection.request<void>('/a'), timesOut);
    await connection.request<void>('/b');
    expect(sockets, hasLength(4));
  });
}
