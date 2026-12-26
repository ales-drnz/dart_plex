// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// `coalesceGets`: a GET asked for while the same one is in flight waits
/// for it instead of going out again, and one caller's cancellation leaves
/// the others waiting.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

const _credentials = PlexCredentials(
  clientIdentifier: 'c',
  product: 'p',
  version: '1',
  device: 'd',
  deviceName: 'd',
  platform: 'Test',
);

/// Holds every request until the test answers it.
final class _GatedClient extends http.BaseClient {
  final List<_Held> held = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final h = _Held(request);
    held.add(h);
    if (request case http.Abortable(:final abortTrigger?)) {
      unawaited(abortTrigger.then((_) => h.aborted = true));
    }
    return h.response.future;
  }
}

final class _Held {
  final http.BaseRequest request;
  final Completer<http.StreamedResponse> response = Completer();
  bool aborted = false;
  _Held(this.request);

  void answer(Object? json, {int status = 200}) => response.complete(
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(json))),
      status,
      headers: {'content-type': 'application/json'},
    ),
  );
}

void main() {
  late _GatedClient gate;

  PlexConnection connect({bool coalesceGets = true}) {
    final connection = PlexConnection(
      credentials: _credentials,
      httpClient: gate,
      coalesceGets: coalesceGets,
    )..baseUrl = 'http://server.test';
    addTearDown(connection.close);
    return connection;
  }

  /// Lets the requests asked for so far reach the client.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() => gate = _GatedClient());

  test('two identical GETs in flight send one request', () async {
    final c = connect();
    final a = c.request<Object?>(
      '/library/sections',
      queryParameters: {'a': 1},
    );
    final b = c.request<Object?>(
      '/library/sections',
      queryParameters: {'a': 1},
    );
    await settle();
    expect(gate.held, hasLength(1));
    gate.held.single.answer({'n': 1});
    expect((await a).data, {'n': 1});
    expect((await b).data, {'n': 1});
  });

  test('each caller gets its own decoded body', () async {
    final c = connect();
    final a = c.request<Map<String, Object?>>('/library/sections');
    final b = c.request<Map<String, Object?>>('/library/sections');
    await settle();
    gate.held.single.answer({'n': 1});
    final first = (await a).data!;
    first['n'] = 2;
    expect((await b).data, {'n': 1});
  });

  test('joined byte bodies and headers are copies', () async {
    final c = connect();
    final a = c.requestBytes('/photo', absoluteUrl: false);
    final b = c.requestBytes('/photo', absoluteUrl: false);
    await settle();
    gate.held.single.response.complete(
      http.StreamedResponse(
        Stream.value([1, 2, 3]),
        200,
        headers: {'content-type': 'image/png'},
      ),
    );
    final ra = await a;
    final rb = await b;
    ra.data![0] = 9;
    ra.headers['content-type'] = 'x';
    expect(rb.data, Uint8List.fromList([1, 2, 3]));
    expect(rb.headers['content-type'], 'image/png');
  });

  test('a GET with another query, header or token goes out', () async {
    final c = connect();
    unawaited(
      c.request<Object?>('/library/sections', queryParameters: {'a': 1}),
    );
    unawaited(
      c.request<Object?>('/library/sections', queryParameters: {'a': 2}),
    );
    unawaited(
      c.request<Object?>('/library/sections', extraHeaders: {'X-A': '1'}),
    );
    unawaited(
      c.request<Object?>('/library/sections', extraHeaders: {'X-A': '2'}),
    );
    await settle();
    c.token = 'other';
    unawaited(
      c.request<Object?>('/library/sections', queryParameters: {'a': 1}),
    );
    await settle();
    expect(gate.held, hasLength(5));
    for (final h in gate.held) {
      h.answer(null);
    }
  });

  test('a GET after the first one answered goes out again', () async {
    final c = connect();
    final a = c.request<Object?>('/library/sections');
    await settle();
    gate.held.single.answer(1);
    await a;
    final b = c.request<Object?>('/library/sections');
    await settle();
    expect(gate.held, hasLength(2));
    gate.held.last.answer(2);
    expect((await b).data, 2);
  });

  test('other methods are never joined', () async {
    final c = connect();
    unawaited(c.request<Object?>('/library/sections', method: 'POST'));
    unawaited(c.request<Object?>('/library/sections', method: 'POST'));
    unawaited(c.request<Object?>('/library/sections', method: 'DELETE'));
    unawaited(c.request<Object?>('/library/sections', method: 'DELETE'));
    await settle();
    expect(gate.held, hasLength(4));
    for (final h in gate.held) {
      h.answer(null);
    }
  });

  test('a GET after a write does not join one from before it', () async {
    final c = connect();
    final before = c.request<Object?>('/library/sections');
    await settle();
    final write = c.request<Object?>('/library/sections', method: 'POST');
    await settle();
    final during = c.request<Object?>('/library/sections');
    await settle();
    gate.held[1].answer(null);
    await write;
    final after = c.request<Object?>('/library/sections');
    await settle();
    // before, the write, the GET asked during it, the GET after it.
    expect(gate.held, hasLength(4));
    gate.held[0].answer('old');
    gate.held[2].answer('during');
    gate.held[3].answer('new');
    expect((await before).data, 'old');
    expect((await during).data, 'during');
    expect((await after).data, 'new');
  });

  test('coalesce: false sends that GET on its own', () async {
    final c = connect();
    unawaited(c.request<Object?>('/library/sections'));
    unawaited(c.request<Object?>('/library/sections', coalesce: false));
    unawaited(
      c.requestJson<Object?>('/library/sections', (j) => j, coalesce: false),
    );
    await settle();
    expect(gate.held, hasLength(3));
    for (final h in gate.held) {
      h.answer(null);
    }
  });

  test('coalesceGets: false sends every GET', () async {
    final c = connect(coalesceGets: false);
    final a = c.request<Object?>('/library/sections');
    final b = c.request<Object?>('/library/sections');
    await settle();
    expect(gate.held, hasLength(2));
    for (final h in gate.held) {
      h.answer(1);
    }
    await Future.wait([a, b]);
  });

  test('a caller that cancels leaves the others waiting', () async {
    final c = connect();
    final token = PlexCancelToken();
    final a = c.request<Object?>('/library/sections', cancelToken: token);
    final b = c.request<Object?>('/library/sections');
    await settle();
    token.cancel();
    await expectLater(
      a,
      throwsA(
        isA<PlexException>().having(
          (e) => e.type,
          'type',
          PlexErrorType.cancelled,
        ),
      ),
    );
    expect(gate.held.single.aborted, isFalse);
    gate.held.single.answer({'n': 1});
    expect((await b).data, {'n': 1});
  });

  test('the request stops when every caller has cancelled', () async {
    final c = connect();
    final t1 = PlexCancelToken();
    final t2 = PlexCancelToken();
    final a = c.request<Object?>('/library/sections', cancelToken: t1);
    final b = c.request<Object?>('/library/sections', cancelToken: t2);
    await settle();
    t1.cancel();
    await expectLater(a, throwsA(isA<PlexException>()));
    expect(gate.held.single.aborted, isFalse);
    t2.cancel();
    await expectLater(b, throwsA(isA<PlexException>()));
    await settle();
    expect(gate.held.single.aborted, isTrue);

    // A new caller does not join the abandoned request.
    final again = c.request<Object?>('/library/sections');
    await settle();
    expect(gate.held, hasLength(2));
    gate.held.last.answer(3);
    expect((await again).data, 3);
  });

  test('a caller whose token is already cancelled fails at once', () async {
    final c = connect();
    final b = c.request<Object?>('/library/sections');
    final a = c.request<Object?>(
      '/library/sections',
      cancelToken: PlexCancelToken()..cancel(),
    );
    await expectLater(a, throwsA(isA<PlexException>()));
    await settle();
    gate.held.single.answer(1);
    expect((await b).data, 1);
  });

  test('a failure reaches every caller', () async {
    final c = connect();
    final a = c.request<Object?>('/library/sections');
    final b = c.request<Object?>('/library/sections');
    await settle();
    gate.held.single.answer({'x': 1}, status: 500);
    final failed = throwsA(
      isA<PlexException>().having((e) => e.statusCode, 'status', 500),
    );
    await Future.wait([expectLater(a, failed), expectLater(b, failed)]);
  });

  test('typed calls of the client are joined too', () async {
    final plex = PlexClient(credentials: _credentials, httpClient: gate)
      ..connect('http://server.test', accessToken: 't');
    addTearDown(plex.close);
    final a = plex.server.identity();
    final b = plex.server.identity();
    await settle();
    expect(gate.held, hasLength(1));
    gate.held.single.answer({
      'MediaContainer': {'machineIdentifier': 's', 'version': '1.43.6'},
    });
    expect((await a).machineIdentifier, 's');
    expect((await b).machineIdentifier, 's');
  });

  test('a renewer that asks for the refused GET again does not wait for '
      'itself', () async {
    final c = connect()..token = 'old';
    c.renewal.renewer = (rejected) async {
      // Checks the server with the refused token before answering.
      try {
        await c.request<Object?>('/identity');
      } on PlexException {
        // Refused, as expected.
      }
      return 'new';
    };
    final answer = c.request<Object?>('/identity');
    await settle();
    gate.held.single.answer(null, status: 401);
    await settle();
    // The renewer's own GET went out instead of joining the refused one.
    expect(gate.held, hasLength(2));
    gate.held[1].answer(null, status: 401);
    await settle();
    await settle();
    expect(gate.held, hasLength(3));
    expect(gate.held[2].request.headers['X-Plex-Token'], 'new');
    gate.held[2].answer({'ok': true});
    expect((await answer).data, {'ok': true});
  });

  test(
    'a GET sent alone keeps later GETs from joining one from before it',
    () async {
      final c = connect();
      final before = c.request<Object?>('/a');
      await settle();
      final alone = c.request<Object?>('/b', coalesce: false);
      await settle();
      final after = c.request<Object?>('/a');
      await settle();
      // before, the GET sent alone, the GET after it.
      expect(gate.held, hasLength(3));
      gate.held[0].answer('old');
      gate.held[1].answer(null);
      gate.held[2].answer('new');
      expect((await before).data, 'old');
      await alone;
      expect((await after).data, 'new');
    },
  );

  test('the client\'s request() takes coalesce: false', () async {
    final client = PlexClient(credentials: _credentials, httpClient: gate)
      ..connect('http://server.test', accessToken: 't');
    addTearDown(client.close);
    unawaited(client.request<Object?>('/a'));
    unawaited(client.request<Object?>('/a', coalesce: false));
    await settle();
    expect(gate.held, hasLength(2));
    for (final h in gate.held) {
      h.answer(null);
    }
  });

  test(
    'a timeline report is never joined and cuts off the GETs before it',
    () async {
      final plex = PlexClient(credentials: _credentials, httpClient: gate)
        ..connect('http://server.test', accessToken: 't');
      addTearDown(plex.close);
      final before = plex.request<Object?>('/hubs/continueWatching');
      await settle();
      final report = plex.playback.timeline(
        ratingKey: '1',
        playState: PlexPlayState.stopped,
        timeMs: 10,
        durationMs: 100,
      );
      await settle();
      final after = plex.request<Object?>('/hubs/continueWatching');
      await settle();
      expect(gate.held, hasLength(3));
      expect(gate.held[1].request.url.path, '/:/timeline');
      gate.held[0].answer('old');
      gate.held[1].answer(null);
      gate.held[2].answer('new');
      expect((await before).data, 'old');
      await report;
      expect((await after).data, 'new');
    },
  );
}
