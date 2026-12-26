// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A change of user while a request is under way: a request that would
/// have to be sent again fails with its own error, and never comes back
/// with the answer meant for the next user.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/io.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

String? _tokenOf(HttpHeaders headers) => headers.value('x-plex-token');

void main() {
  late HttpServer server;
  late PlexConnection connection;

  /// The token and the request line of every request, as it arrived.
  late List<String> seen;

  /// Answers one request; the default says whose token it came with.
  late Future<void> Function(HttpRequest request, String? token) respond;

  Future<void> sayWho(HttpRequest request, String? token) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({'user': token}));
    await request.response.close();
  }

  Future<void> status(HttpRequest request, int code) async {
    request.response.statusCode = code;
    await request.response.close();
  }

  setUp(() async {
    seen = [];
    respond = sayWho;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final token = _tokenOf(request.headers);
      seen.add('$token ${request.uri.path}');
      await respond(request, token);
    });
    connection =
        PlexConnection(
            credentials: _credentials,
            retryPolicy: const PlexRetryPolicy(
              initialDelay: Duration(milliseconds: 1),
            ),
          )
          ..baseUrl = 'http://127.0.0.1:${server.port}'
          ..token = 'alice';
  });

  tearDown(() async {
    connection.close();
    await server.close(force: true);
  });

  Matcher failsWith(int status) => throwsA(
    isA<PlexException>().having((e) => e.statusCode, 'statusCode', status),
  );

  group('the retry policy', () {
    test('does not repeat a request as the next user', () async {
      respond = (request, token) async {
        connection.token = 'bob';
        respond = sayWho;
        await status(request, 503);
      };
      await expectLater(connection.request<Object>('/me'), failsWith(503));
      expect(seen, ['alice /me']);
    });

    test('nor when the user changes during the wait', () async {
      final slow =
          PlexConnection(
              credentials: _credentials,
              retryPolicy: const PlexRetryPolicy(),
            )
            ..baseUrl = connection.baseUrl
            ..token = 'alice';
      addTearDown(slow.close);
      respond = (request, token) async {
        respond = sayWho;
        request.response.headers.set('retry-after', '1');
        await status(request, 503);
        Timer(const Duration(milliseconds: 200), () => slow.token = 'bob');
      };
      await expectLater(slow.request<Object>('/me'), failsWith(503));
      expect(seen, ['alice /me']);
    });

    test('nor when the first user is back by then', () async {
      respond = (request, token) async {
        connection
          ..token = 'bob'
          ..token = 'alice';
        respond = sayWho;
        await status(request, 503);
      };
      await expectLater(connection.request<Object>('/me'), failsWith(503));
      expect(seen, ['alice /me']);
    });

    test('nor after a lost connection', () async {
      respond = (request, token) async {
        connection.token = 'bob';
        respond = sayWho;
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
      };
      await expectLater(
        connection.request<Object>('/me'),
        throwsA(
          isA<PlexException>().having(
            (e) => e.type,
            'type',
            PlexErrorType.connection,
          ),
        ),
      );
      expect(seen, ['alice /me']);
    });

    test('repeats it when the same token is set again', () async {
      respond = (request, token) async {
        connection.token = 'alice';
        respond = sayWho;
        await status(request, 503);
      };
      final res = await connection.request<Object>('/me');
      expect(res.data, {'user': 'alice'});
      expect(seen, ['alice /me', 'alice /me']);
    });

    test('requestStream', () async {
      respond = (request, token) async {
        connection.token = 'bob';
        respond = sayWho;
        await status(request, 503);
      };
      await expectLater(
        connection.requestStream('/me', absoluteUrl: false),
        failsWith(503),
      );
      expect(seen, ['alice /me']);
    });

    test('downloadToFile', () async {
      final dir = await Directory.systemTemp.createTemp('session_change');
      addTearDown(() => dir.delete(recursive: true));
      final client = PlexClient(
        credentials: _credentials,
        retryPolicy: const PlexRetryPolicy(
          initialDelay: Duration(milliseconds: 1),
        ),
      )..connect(connection.baseUrl!);
      addTearDown(client.close);
      void signIn(String who) =>
          client.connect(connection.baseUrl!, accessToken: who);
      signIn('alice');
      respond = (request, token) async {
        signIn('bob');
        respond = sayWho;
        await status(request, 503);
      };
      await expectLater(
        client.downloadToFile('/me', '${dir.path}/me', absoluteUrl: false),
        failsWith(503),
      );
      expect(seen, ['alice /me']);
      expect(dir.listSync(), isEmpty);
    });

    test('a GET two callers share fails for both; the next user\'s own GET '
        'goes out', () async {
      final arrived = Completer<void>();
      final go = Completer<void>();
      respond = (request, token) async {
        respond = sayWho;
        arrived.complete();
        await go.future;
        await status(request, 503);
      };
      final first = connection.request<Object>('/me');
      final second = connection.request<Object>('/me');
      final both = Future.wait([
        expectLater(first, failsWith(503)),
        expectLater(second, failsWith(503)),
      ]);
      await arrived.future;
      connection.token = 'bob';
      expect((await connection.request<Object>('/me')).data, {'user': 'bob'});
      go.complete();
      await both;
      expect(seen, ['alice /me', 'bob /me']);
    });

    test('a GET asked for by a user who signs in again does not join the '
        'one from before', () async {
      final arrived = Completer<void>();
      final go = Completer<void>();
      respond = (request, token) async {
        respond = sayWho;
        arrived.complete();
        await go.future;
        await status(request, 503);
      };
      final before = expectLater(
        connection.request<Object>('/me'),
        failsWith(503),
      );
      await arrived.future;
      connection
        ..token = 'bob'
        ..token = 'alice';
      final after = connection.request<Object>('/me');
      go.complete();
      await before;
      expect((await after).data, {'user': 'alice'});
    });
  });

  group('a redirect', () {
    test('goes on with the token the request was sent with', () async {
      respond = (request, token) async {
        connection.token = 'bob';
        respond = sayWho;
        request.response.headers.set('location', '/you');
        await status(request, 302);
      };
      final res = await connection.request<Object>('/me');
      expect(res.data, {'user': 'alice'});
      expect(seen, ['alice /me', 'alice /you']);
    });
  });

  group('the token renewal', () {
    test('does not repeat a refused request as the next user, nor ask the '
        'renewer', () async {
      var asked = 0;
      connection.renewal.renewer = (_) async {
        asked++;
        return 'alice-2';
      };
      respond = (request, token) async {
        connection.token = 'bob';
        respond = sayWho;
        await status(request, 401);
      };
      await expectLater(connection.request<Object>('/me'), failsWith(401));
      expect(seen, ['alice /me']);
      expect(asked, 0);
    });

    test('nor when the user changes while the renewer works', () async {
      connection.renewal.renewer = (_) async {
        connection.token = 'bob';
        return 'alice-2';
      };
      respond = (request, token) async {
        respond = sayWho;
        await status(request, 401);
      };
      await expectLater(connection.request<Object>('/me'), failsWith(401));
      expect(seen, ['alice /me']);
      expect(connection.token, 'bob');
    });

    test('a user refused while the renewal of another is under way gets a '
        'renewal of its own', () async {
      final slow = Completer<String?>();
      connection.renewal.renewer = (rejected) =>
          rejected == 'alice' ? slow.future : Future.value('bob-2');
      respond = (request, token) =>
          token == 'bob-2' ? sayWho(request, token) : status(request, 401);
      final alice = expectLater(
        connection.request<Object>('/me'),
        failsWith(401),
      );
      while (seen.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      connection.token = 'bob';
      final bob = connection.request<Object>('/you');
      Timer(const Duration(milliseconds: 100), () => slow.complete('alice-2'));
      expect((await bob).data, {'user': 'bob-2'});
      expect(connection.token, 'bob-2');
      await alice;
    });

    test('a GET sent with coalesce: false is still renewed: the server '
        'refused it without doing anything', () async {
      connection.renewal.renewer = (_) async => 'alice-2';
      respond = (request, token) =>
          token == 'alice' ? status(request, 401) : sayWho(request, token);
      final res = await connection.request<Object>('/me', coalesce: false);
      expect(res.data, {'user': 'alice-2'});
      expect(seen, ['alice /me', 'alice-2 /me']);
    });

    test(
      'is not a change of user: other requests are still repeated',
      () async {
        connection.renewal.renewer = (_) async => 'alice-2';
        final renewed = Completer<void>();
        var failed = false;
        respond = (request, token) async {
          if (request.uri.path == '/slow' && !failed) {
            failed = true;
            await renewed.future;
            return status(request, 503);
          }
          return token == 'alice'
              ? status(request, 401)
              : sayWho(request, token);
        };
        final slow = connection.request<Object>('/slow');
        final res = await connection.request<Object>('/me');
        expect(res.data, {'user': 'alice-2'});
        renewed.complete();
        expect((await slow).data, {'user': 'alice-2'});
      },
    );
  });
}
