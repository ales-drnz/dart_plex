@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

/// What an app writes to log or count bodies: the answer passes through an
/// `async*` function.
class _CountingClient extends http.BaseClient {
  final http.Client _inner = http.Client();
  int bytes = 0;
  final bool copies;
  _CountingClient({this.copies = false});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final http.BaseRequest out;
    if (copies) {
      // A client that sends a request of its own, without the original's
      // trigger: the abort trigger stays behind.
      out = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = await request.finalize().toBytes();
    } else {
      out = request;
    }
    final res = await _inner.send(out);
    Stream<List<int>> count() async* {
      await for (final chunk in res.stream) {
        bytes += chunk.length;
        yield chunk;
      }
    }

    return http.StreamedResponse(count(), res.statusCode, headers: res.headers);
  }

  @override
  void close() => _inner.close();
}

void main() {
  late HttpServer server;
  setUp(() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      req.response.contentLength = 1000;
      req.response.write('{"a":');
      await req.response.flush();
      // The rest never comes.
    });
  });
  tearDown(() => server.close(force: true));

  Future<List<Object>> uncaughtOf(
    Future<void> Function(PlexClient client) body, {
    Duration receiveTimeout = const Duration(seconds: 30),
    bool copies = false,
  }) async {
    final uncaught = <Object>[];
    await runZonedGuarded(() async {
      final inner = _CountingClient(copies: copies);
      final client =
          PlexClient(
              credentials: const PlexCredentials(
                clientIdentifier: 'a',
                product: 'b',
                version: '1',
                device: 'd',
                deviceName: 'c',
                platform: 'l',
              ),
              httpClient: inner,
              receiveTimeout: receiveTimeout,
            )
            ..connect('http://127.0.0.1:${server.port}')
            ..setToken('t');
      await body(client);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      inner.close();
    }, (e, _) => uncaught.add(e));
    return uncaught;
  }

  test('a cancellation in the body leaves no uncaught error', () async {
    final uncaught = await uncaughtOf((client) async {
      final token = PlexCancelToken();
      Timer(const Duration(milliseconds: 200), token.cancel);
      await expectLater(
        client.request<Object?>('/x', cancelToken: token),
        throwsA(
          isA<PlexException>().having(
            (e) => e.isCancelled,
            'isCancelled',
            true,
          ),
        ),
      );
    });
    expect(uncaught, isEmpty);
  });

  test('a body that stalls leaves no uncaught error', () async {
    final uncaught = await uncaughtOf((client) async {
      await expectLater(
        client.request<Object?>('/x'),
        throwsA(
          isA<PlexException>().having(
            (e) => e.type,
            'type',
            PlexErrorType.timeout,
          ),
        ),
      );
    }, receiveTimeout: const Duration(milliseconds: 300));
    expect(uncaught, isEmpty);
  });

  test('a client that copies the request does not hold back a timeout or a '
      'cancellation', () async {
    await uncaughtOf(
      (client) async {
        await expectLater(
          client.request<Object?>('/x').timeout(const Duration(seconds: 3)),
          throwsA(isA<PlexException>()),
        );
        final token = PlexCancelToken();
        Timer(const Duration(milliseconds: 100), token.cancel);
        await expectLater(
          client
              .request<Object?>('/x', cancelToken: token)
              .timeout(const Duration(seconds: 3)),
          throwsA(isA<PlexException>()),
        );
      },
      receiveTimeout: const Duration(milliseconds: 300),
      copies: true,
    );
  });
}
