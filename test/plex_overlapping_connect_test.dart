// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// `connectToResource` while something else happens to the client: a
/// second call, `connect`, `disconnect`, `close`, a cancellation, a token
/// that has to be renewed. Against servers on loopback ports.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

/// A server that says it is [id]. `/identity` waits for [identity] and
/// everything else for [rest]; [accepts] names the only good token.
class _Pms {
  String id;
  final HttpServer _server;
  String? accepts;
  Future<void> identity = Future.value();
  Future<void> rest = Future.value();

  /// What an answer to one path waits for besides.
  final Map<String, Future<void>> held = {};

  /// Path and token of every request, oldest first.
  final List<(String, String?)> asked = [];

  /// Completed by the first request that is not `/identity`.
  final Completer<void> verifying = Completer<void>();

  _Pms._(this.id, this._server);

  static Future<_Pms> start(String id) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final pms = _Pms._(id, server);
    server.listen(pms._answer);
    addTearDown(() => server.close(force: true));
    return pms;
  }

  Future<void> _answer(HttpRequest request) async {
    final token = request.headers.value('x-plex-token');
    asked.add((request.uri.path, token));
    final open = request.uri.path == '/identity';
    if (!open && !verifying.isCompleted) verifying.complete();
    final ok = open || accepts == null || token == accepts;
    await (open ? identity : rest);
    if (!ok) await held[request.uri.path];
    request.response
      ..statusCode = ok ? 200 : 401
      ..headers.contentType = ContentType.json
      ..write(
        jsonEncode({
          'MediaContainer': {'machineIdentifier': id},
        }),
      );
    try {
      await request.response.close();
    } on Object {
      // The client hung up, as some tests make it do.
    }
  }

  String get url => 'http://127.0.0.1:${_server.port}';

  int count(String path) => asked.where((r) => r.$1 == path).length;

  PlexResource resource({String token = 'server-token'}) =>
      PlexResource.fromJson({
        'name': id,
        'clientIdentifier': id,
        'provides': 'server',
        'accessToken': token,
        'owned': true,
        'connections': [
          {
            'protocol': 'http',
            'address': '127.0.0.1',
            'port': _server.port,
            'uri': url,
            'local': true,
            'relay': false,
            'IPv6': false,
          },
        ],
      });
}

/// The loopback servers for real; plex.tv lists no device and is never
/// reached.
class _Net extends http.BaseClient {
  final IOClient _io = IOClient();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      request.url.host == '127.0.0.1'
      ? _io.send(request)
      : http.StreamedResponse(Stream.value(utf8.encode('[]')), 200);

  @override
  void close() => _io.close();
}

final _cancelled = throwsA(
  isA<PlexException>().having((e) => e.type, 'type', PlexErrorType.cancelled),
);

void main() {
  late _Pms old;
  late _Pms a;
  late _Pms b;
  late PlexClient plex;
  late http.Client net;

  setUp(() async {
    old = await _Pms.start('old');
    a = await _Pms.start('a');
    b = await _Pms.start('b');
    net = _Net();
    plex = PlexClient(credentials: testCredentials, httpClient: net)
      ..connect(old.url, accessToken: 'old-token');
    addTearDown(net.close);
  });

  void expectUntouched() {
    expect(plex.baseUrl, old.url);
    expect(plex.token, 'old-token');
    expect(plex.accountToken, 'old-token');
    expect(plex.connection, isNull);
  }

  group('another server chosen meanwhile', () {
    test('the last choice wins, also when the first answers after '
        'it', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final first = plex.connectToResource(a.resource());
      final superseded = expectLater(first, _cancelled);
      await a.verifying.future;

      await plex.connectToResource(b.resource(token: 'b-token'));
      gate.complete();
      await superseded;
      await pumpEventQueue();

      expect(plex.baseUrl, b.url);
      expect(plex.token, 'b-token');
      expect(plex.connection!.uri, b.url);
    });

    test('the first failing does not undo the second', () async {
      final gateA = Completer<void>();
      final gateB = Completer<void>();
      a
        ..accepts = 'another'
        ..rest = gateA.future;
      b.rest = gateB.future;
      final first = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      final second = plex.connectToResource(b.resource(token: 'b-token'));
      await b.verifying.future;
      gateA.complete();
      await first;
      gateB.complete();
      await second;

      expect(plex.baseUrl, b.url);
      expect(plex.token, 'b-token');
    });

    test('while still looking for a connection too', () async {
      final gate = Completer<void>();
      a.identity = gate.future;
      final first = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await plex.connectToResource(b.resource());
      await first;
      gate.complete();
      await pumpEventQueue();
      expect(plex.baseUrl, b.url);
      expect(a.verifying.isCompleted, isFalse);
    });
  });

  test('until the new server is verified the client stays on the old '
      'one', () async {
    final gate = Completer<void>();
    a.rest = gate.future;
    final connecting = plex.connectToResource(a.resource());
    await a.verifying.future;

    expectUntouched();
    await plex.request<Object>('/for-the-old-server');
    expect(old.asked, [('/for-the-old-server', 'old-token')]);

    gate.complete();
    await connecting;
    expect(plex.baseUrl, a.url);
    expect(plex.token, 'server-token');
    expect(plex.accountToken, 'old-token');
    expect(a.count('/for-the-old-server'), 0);
  });

  group('what the app does meanwhile ends it with cancelled:', () {
    for (final (name, act, url)
        in <(String, void Function(), String? Function())>[
          ('connect', () => plex.connect(b.url), () => b.url),
          (
            'connectTo',
            () => plex.connectTo(b.resource().connections.single),
            () => b.url,
          ),
          ('disconnect', () => plex.disconnect(), () => null),
          ('clearSession', () => plex.clearSession(), () => old.url),
          ('close', () => plex.close(), () => old.url),
        ]) {
      test(name, () async {
        final gate = Completer<void>();
        a.rest = gate.future;
        final connecting = expectLater(
          plex.connectToResource(a.resource()),
          _cancelled,
        );
        await a.verifying.future;
        act();
        final token = plex.token;
        // At once, not when the server answers.
        await connecting;
        gate.complete();
        await pumpEventQueue();

        expect(plex.baseUrl, url());
        expect(plex.token, token);
        expect(plex.token, isNot('server-token'));
      });
    }

    test('but a connect() that is refused leaves it alone', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final connecting = plex.connectToResource(a.resource());
      await a.verifying.future;
      expect(() => plex.connect('not a url'), throwsA(isA<PlexException>()));
      gate.complete();
      await connecting;
      expect(plex.baseUrl, a.url);
    });
  });

  test('disconnect clears the address, the token and the connection', () async {
    await plex.connectToResource(a.resource());
    plex.disconnect();
    expect(plex.baseUrl, isNull);
    expect(plex.token, isNull);
    expect(plex.accountToken, isNull);
    expect(plex.connection, isNull);
    expect(plex.connectionKind, isNull);
  });

  group('the same server asked for again', () {
    test('shares one attempt and its result', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final first = plex.connectToResource(a.resource());
      await a.verifying.future;
      final second = plex
          .withCancelToken(PlexCancelToken())
          .connectToResource(a.resource());
      gate.complete();
      expect(await second, same(await first));
      expect(a.count('/identity'), 1);
      expect(a.count('/'), 1);
      expect(plex.baseUrl, a.url);
    });

    test('and its error', () async {
      a.accepts = 'another';
      await Future.wait([
        for (var i = 0; i < 3; i++)
          expectLater(
            plex.connectToResource(a.resource()),
            throwsA(
              isA<PlexException>().having((e) => e.statusCode, 'status', 401),
            ),
          ),
      ]);
      expect(a.count('/'), 1);
      expectUntouched();
    });

    test('with another token is another connection', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final first = expectLater(
        plex.connectToResource(a.resource(token: 'alice')),
        _cancelled,
      );
      await a.verifying.future;
      final second = plex.connectToResource(a.resource(token: 'bob'));
      gate.complete();
      await first;
      await second;
      expect(plex.token, 'bob');
    });

    test('a finished attempt is not handed out again', () async {
      await plex.connectToResource(a.resource());
      await plex.connectToResource(a.resource());
      expect(a.count('/'), 2);
    });

    test("the guide's withReconnect with three calls at once", () async {
      a.identity = Future.delayed(const Duration(milliseconds: 50));
      final server = a.resource();
      // Nothing listens here any more.
      final gone = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      plex.connect('http://127.0.0.1:${gone.port}', accessToken: 't');
      await gone.close(force: true);

      Future<T> withReconnect<T>(Future<T> Function() call) async {
        try {
          return await call();
        } on PlexException catch (e) {
          if (!e.isNetworkFailure) rethrow;
          await plex.connectToResource(server);
          return call();
        }
      }

      final answers = await Future.wait([
        for (var i = 0; i < 3; i++)
          withReconnect(() => plex.request<Object>('/call$i')),
      ]);
      expect(answers.map((r) => r.statusCode), [200, 200, 200]);
      expect(plex.baseUrl, a.url);
    });
  });

  group('cancelling the view', () {
    test('while it looks for a connection ends it at once', () async {
      final gate = Completer<void>();
      a.identity = gate.future;
      final token = PlexCancelToken();
      final connecting = plex
          .withCancelToken(token)
          .connectToResource(a.resource());
      Timer(const Duration(milliseconds: 30), token.cancel);
      final watch = Stopwatch()..start();
      await expectLater(connecting, _cancelled);
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      gate.complete();
      expectUntouched();
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('findConnection too', () async {
      final gate = Completer<void>();
      a.identity = gate.future;
      final token = PlexCancelToken();
      final finding = plex
          .withCancelToken(token)
          .account
          .findConnection(a.resource());
      Timer(const Duration(milliseconds: 30), token.cancel);
      final watch = Stopwatch()..start();
      await expectLater(finding, _cancelled);
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      await expectLater(
        plex.withCancelToken(token).account.findConnection(a.resource()),
        _cancelled,
      );
      gate.complete();
    });

    test('leaves another caller of the same server waiting', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final token = PlexCancelToken();
      final left = expectLater(
        plex.withCancelToken(token).connectToResource(a.resource()),
        _cancelled,
      );
      final stays = plex.connectToResource(a.resource());
      await a.verifying.future;
      token.cancel();
      await left;
      gate.complete();
      await stays;
      expect(plex.baseUrl, a.url);
      expect(token.listenerCount, 0);
    });

    test('by the last caller stops it, and the next one starts '
        'anew', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final token = PlexCancelToken();
      final left = expectLater(
        plex.withCancelToken(token).connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      token.cancel();
      await left;
      expectUntouched();
      gate.complete();
      await plex.connectToResource(a.resource());
      expect(plex.baseUrl, a.url);
    });

    test('a view cancelled before the call does not end another '
        'one', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final stays = plex.connectToResource(a.resource());
      await a.verifying.future;
      final gone = PlexCancelToken()..cancel();
      await expectLater(
        plex.withCancelToken(gone).connectToResource(b.resource()),
        _cancelled,
      );
      gate.complete();
      await stays;
      expect(plex.baseUrl, a.url);
    });
  });

  group('a refused token is renewed before the server is given up:', () {
    test('by tokenRenewer', () async {
      a.accepts = 'fresh';
      final rejected = <String?>[];
      plex.tokenRenewer = (token) async {
        rejected.add(token);
        return 'fresh';
      };
      await plex.connectToResource(a.resource(token: 'stale'));
      expect(rejected, ['stale']);
      expect(plex.token, 'fresh');
      expect(plex.baseUrl, a.url);
      expect(plex.accountToken, 'old-token');
    });

    test('and when the new one is refused too, nothing changes', () async {
      a.accepts = 'neither';
      plex.tokenRenewer = (_) async => 'fresh';
      await expectLater(
        plex.connectToResource(a.resource()),
        throwsA(
          isA<PlexException>().having((e) => e.statusCode, 'status', 401),
        ),
      );
      expect(a.asked.map((r) => r.$2), [null, 'server-token', 'fresh']);
      expectUntouched();
    });

    test("never with the token of the renewal another user's request "
        'waits for', () async {
      old.accepts = 'alice-fresh';
      a.accepts = 'bob-fresh';
      final gate = Completer<void>();
      final renewing = Completer<void>();
      plex = PlexClient(credentials: testCredentials, httpClient: net)
        ..connect(old.url, accessToken: 'alice')
        ..tokenRenewer = (token) async {
          if (token == 'alice') {
            renewing.complete();
            await gate.future;
          }
          return '$token-fresh';
        };
      final alices = plex.request<Object>('/hers');
      await renewing.future;
      final connecting = plex.connectToResource(a.resource(token: 'bob'));
      Timer(const Duration(milliseconds: 100), gate.complete);
      await connecting;
      expect(plex.token, 'bob-fresh');
      expect(a.asked.map((r) => r.$2), isNot(contains('alice-fresh')));
      await alices.then<void>((_) {}, onError: (Object _) {});
    });

    test('a renewer that never ends does not hold the next server', () async {
      a.accepts = 'fresh';
      plex.tokenRenewer = (_) => Completer<String?>().future;
      final first = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      await plex.connectToResource(b.resource());
      await first;
      expect(plex.baseUrl, b.url);
    });
  });

  test('without verifyToken the same rules hold', () async {
    final gate = Completer<void>();
    a.identity = gate.future;
    final first = expectLater(
      plex.connectToResource(a.resource(), verifyToken: false),
      _cancelled,
    );
    plex.connect(b.url);
    await first;
    gate.complete();
    await plex.connectToResource(a.resource(), verifyToken: false);
    expect(plex.token, 'server-token');
    expect(a.count('/'), 0);
  });

  group('a tokenRenewer that acts on the client itself', () {
    test('setToken() inside it is a renewal: the request goes out '
        'again', () async {
      old.accepts = 'new';
      plex.tokenRenewer = (_) async {
        await Future<void>.delayed(Duration.zero);
        plex.setToken('new');
        return 'new';
      };
      expect((await plex.request<Object>('/x')).statusCode, 200);
      expect(old.asked, [('/x', 'old-token'), ('/x', 'new')]);
    });

    test('and so is connect() with a token', () async {
      old.accepts = 'new';
      plex.tokenRenewer = (_) async {
        plex.connect(old.url, accessToken: 'new');
        return 'new';
      };
      expect((await plex.request<Object>('/x')).statusCode, 200);
      expect(plex.accountToken, 'old-token');
    });

    test('and connectToResource()', () async {
      old.accepts = 'new';
      plex.tokenRenewer = (_) async {
        await plex.connectToResource(old.resource(token: 'new'));
        return plex.token;
      };
      expect((await plex.request<Object>('/x')).statusCode, 200);
      expect(plex.token, 'new');
    });

    test('and useJwt(), while connectToResource() waits for it', () async {
      final jwt = PlexJwt.parse('e30.eyJleHAiOjQxMDI0NDQ4MDB9.c2ln');
      final session = PlexJwtSession(
        key: await PlexDeviceKey.generate(),
        token: jwt,
      );
      a.accepts = jwt.token;
      plex.tokenRenewer = (_) async {
        await plex.useJwt(session);
        return jwt.token;
      };
      await plex.connectToResource(a.resource());
      expect(plex.baseUrl, a.url);
      expect(plex.token, jwt.token);
    });

    test('a connection started inside it ends with the one that waits for '
        'it', () async {
      final gate = Completer<void>();
      a.accepts = 'new';
      b.identity = gate.future;
      final inner = Completer<Object?>();
      plex.tokenRenewer = (_) async {
        final nested = plex.connectToResource(b.resource());
        nested.then(inner.complete, onError: inner.complete).ignore();
        await nested;
        return 'new';
      };
      final outer = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      while (b.count('/identity') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      plex.disconnect();
      await outer;
      expect(
        await inner.future,
        isA<PlexException>().having((e) => e.isCancelled, 'cancelled', true),
      );
      gate.complete();
      await pumpEventQueue();
      expect(plex.baseUrl, isNull);
    });

    test('and a token set by code of the app elsewhere, once the renewer '
        'answers with it', () async {
      old.accepts = 'new';
      final asked = Completer<void>();
      final signedIn = Completer<String>();
      plex.tokenRenewer = (_) {
        asked.complete();
        return signedIn.future;
      };
      final first = plex.request<Object>('/x');
      await asked.future;
      final second = plex.request<Object>('/y');
      await pumpEventQueue();
      plex.setToken('new');
      // The second one is refused while the renewal is still under way.
      while (old.count('/y') < 1) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      signedIn.complete('new');
      expect((await first).statusCode, 200);
      expect((await second).statusCode, 200);
    });

    test('but not when another user has signed in meanwhile', () async {
      old.accepts = 'alice-new';
      final asked = Completer<void>();
      final signedIn = Completer<void>();
      plex
        ..setToken('alice')
        ..tokenRenewer = (_) async {
          asked.complete();
          await signedIn.future;
          return 'alice-new';
        };
      final refused = expectLater(
        plex.request<Object>('/x'),
        throwsA(
          isA<PlexException>().having((e) => e.statusCode, 'status', 401),
        ),
      );
      await asked.future;
      plex.setToken('bob');
      signedIn.complete();
      await refused;
      expect(plex.token, 'bob');
      expect(old.asked, [('/x', 'alice')]);
    });

    test('nor a token set in its zone after it has answered', () async {
      old.accepts = 'new';
      final later = Completer<void>();
      final done = Completer<void>();
      plex.tokenRenewer = (_) async {
        unawaited(
          later.future.then((_) {
            plex.setToken('bob');
            done.complete();
          }),
        );
        return 'new';
      };
      await plex.request<Object>('/x');
      final gate = Completer<void>();
      old
        ..accepts = 'bob'
        ..rest = gate.future;
      final refused = expectLater(
        plex.request<Object>('/y'),
        throwsA(
          isA<PlexException>().having((e) => e.statusCode, 'status', 401),
        ),
      );
      while (old.count('/y') < 1) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      later.complete();
      await done.future;
      gate.complete();
      await refused;
      expect(old.count('/y'), 1);
    });

    test('while connectToResource tries a token: setToken()', () async {
      a.accepts = 'new';
      plex.tokenRenewer = (_) async {
        plex.setToken('new');
        return 'new';
      };
      await plex.connectToResource(a.resource(token: 'stale'));
      expect(plex.baseUrl, a.url);
      expect(plex.token, 'new');
      expect(plex.accountToken, 'old-token');
    });

    test('while connectToResource tries a token: connectToResource() with '
        'the resource read again', () async {
      a.accepts = 'new';
      plex.tokenRenewer = (_) async {
        await plex.connectToResource(a.resource(token: 'new'));
        return plex.token;
      };
      final picked = await plex.connectToResource(a.resource(token: 'stale'));
      expect(picked.uri, a.url);
      expect(plex.baseUrl, a.url);
      expect(plex.token, 'new');
    });

    test('a sign-out inside it ends the attempt', () async {
      a.accepts = 'new';
      plex.tokenRenewer = (_) async {
        plex.clearSession();
        return 'new';
      };
      await expectLater(
        plex.connectToResource(a.resource(token: 'stale')),
        _cancelled,
      );
      expect(plex.token, isNull);
    });
  });

  test('a token set from outside is another user: a request in flight '
      'that is then refused keeps its error', () async {
    final gate = Completer<void>();
    old
      ..accepts = 'new'
      ..rest = gate.future;
    plex.tokenRenewer = (_) async => 'new';
    final refused = expectLater(
      plex.request<Object>('/x'),
      throwsA(isA<PlexException>().having((e) => e.statusCode, 'status', 401)),
    );
    await old.verifying.future;
    plex.setToken('new');
    gate.complete();
    await refused;
    expect(old.asked, [('/x', 'old-token')]);
  });

  group('a user set while connecting is not overwritten:', () {
    for (final given in ['A-server', '']) {
      test('setToken, resource token "$given"', () async {
        final gate = Completer<void>();
        a
          ..accepts = 'A-renewed'
          ..rest = gate.future;
        plex.tokenRenewer = (_) async => 'A-renewed';
        final connecting = expectLater(
          plex.connectToResource(a.resource(token: given)),
          _cancelled,
        );
        await a.verifying.future;
        plex.setToken('B-token');
        await connecting;
        gate.complete();
        await pumpEventQueue();
        expect(plex.token, 'B-token');
        expect(plex.baseUrl, old.url);
      });
    }

    test('setAccountToken', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final connecting = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      plex.setAccountToken('B-account');
      await connecting;
      gate.complete();
      await pumpEventQueue();
      expect(plex.token, 'old-token');
      expect(plex.accountToken, 'B-account');
    });

    test('useJwt', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final connecting = expectLater(
        plex.connectToResource(a.resource()),
        _cancelled,
      );
      await a.verifying.future;
      // Header, claims with an expiry in 2100, signature.
      final jwt = PlexJwt.parse('e30.eyJleHAiOjQxMDI0NDQ4MDB9.c2ln');
      await plex.useJwt(
        PlexJwtSession(key: await PlexDeviceKey.generate(), token: jwt),
      );
      await connecting;
      gate.complete();
      await pumpEventQueue();
      expect(plex.token, 'old-token');
      expect(plex.accountToken, jwt.token);
    });

    test('the same token again changes nothing', () async {
      final gate = Completer<void>();
      a.rest = gate.future;
      final connecting = plex.connectToResource(a.resource());
      await a.verifying.future;
      plex
        ..setToken('old-token')
        ..setAccountToken('old-token');
      gate.complete();
      await connecting;
      expect(plex.baseUrl, a.url);
    });
  });

  test('a renewal while reconnecting is not a change of user: a request in '
      'flight goes out again with the new token', () async {
    final slow = Completer<void>();
    a.accepts = 'stale';
    await plex.connectToResource(a.resource(token: 'stale'));
    a
      ..accepts = 'fresh'
      ..held['/slow'] = slow.future;
    plex.tokenRenewer = (_) async => 'fresh';
    final answer = plex.request<Object>('/slow');
    while (a.count('/slow') < 1) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await plex.connectToResource(a.resource(token: 'stale'));
    expect(plex.token, 'fresh');
    slow.complete();
    expect((await answer).statusCode, 200);
  });

  test('a resource read again with other addresses is not held to the old '
      'ones', () async {
    final gate = Completer<void>();
    a.identity = gate.future;
    final first = expectLater(plex.connectToResource(a.resource()), _cancelled);
    // The same machine, at the address where b listens.
    b.id = 'a';
    final moved = b.resource();
    await plex.connectToResource(moved);
    await first;
    gate.complete();
    expect(plex.baseUrl, b.url);
  });

  group('an address that redirects from http to https', () {
    for (final (from, to) in [
      ('http://h:32400', 'https://h:32400'),
      ('http://h', 'https://h'),
    ]) {
      test('$from: the token follows as it does once connected', () async {
        final asked = <String>[];
        final client = PlexClient(
          credentials: testCredentials,
          httpClient: MockClient((r) async {
            asked.add('${r.url} ${r.headers['X-Plex-Token']}');
            if (r.url.isScheme('http')) {
              return http.Response(
                '',
                301,
                headers: {'location': '$to${r.url.path}'},
              );
            }
            return r.url.path == '/' && r.headers['X-Plex-Token'] != 't'
                ? http.Response('', 401)
                : http.Response(
                    '{"MediaContainer":{"machineIdentifier":"S"}}',
                    200,
                  );
          }),
        );
        await client.connectToResource(
          PlexResource.fromJson({
            'name': 'S',
            'clientIdentifier': 'S',
            'provides': 'server',
            'accessToken': 't',
            'owned': true,
            'connections': [
              {'uri': from, 'protocol': 'http', 'local': true},
            ],
          }),
        );
        expect(client.baseUrl, from);
        await client.request<Object>('/');
        expect(asked.last, '$to/ t');
      });
    }
  });
}
