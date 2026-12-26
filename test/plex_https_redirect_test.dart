// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A server asked for over `http://` that redirects to `https://`, as
/// behind a reverse proxy: real sockets, with the default ports 80 and 443
/// of `media.example` mapped to two local servers.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:http/io_client.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

String? _tokenOf(HttpHeaders headers) => headers.value('x-plex-token');
void main() {
  late HttpServer proxy;
  late HttpServer server;
  late PlexConnection connection;

  /// The scheme, token and request line of every request, as it arrived.
  late List<String> seen;

  /// Where the proxy on port 80 sends a request.
  late String Function(HttpRequest request) target;
  late int status;

  setUp(() async {
    seen = [];
    status = 301;
    target = (request) => 'https://media.example${request.uri}';
    proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    proxy.listen((request) async {
      seen.add('http ${_tokenOf(request.headers)} ${request.uri}');
      await request.drain<void>();
      request.response
        ..statusCode = status
        ..headers.set('location', target(request));
      await request.response.close();
    });
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      seen.add('https ${_tokenOf(request.headers)} ${request.uri}');
      final response = request.response;
      if (request.uri.path == '/down') {
        response
          ..statusCode = 302
          ..headers.set('location', 'http://media.example/plain');
      } else {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({'ok': true}));
      }
      await response.close();
    });
    // The socket returned for an https URL is used as it is, so the
    // "443" side needs no certificate.
    final io = HttpClient()
      ..connectionFactory = (uri, _, _) => Socket.startConnect(
        InternetAddress.loopbackIPv4,
        uri.isScheme('https') ? server.port : proxy.port,
      );
    connection =
        PlexConnection(credentials: _credentials, httpClient: IOClient(io))
          ..baseUrl = 'http://media.example'
          ..token = 'secret-token';
    addTearDown(() => io.close(force: true));
  });

  tearDown(() async {
    await proxy.close(force: true);
    await server.close(force: true);
  });

  test('a read keeps the token, and finalUri says where it ended', () async {
    final res = await connection.request<Object>('/a?b=c');
    expect(res.data, {'ok': true});
    expect(seen, ['http secret-token /a?b=c', 'https secret-token /a?b=c']);
    expect(res.uri, Uri.parse('http://media.example/a?b=c'));
    expect(res.finalUri, Uri.parse('https://media.example/a?b=c'));
  });

  test('so does requestStream', () async {
    final res = await connection.requestStream('/a', absoluteUrl: false);
    await res.stream.drain<void>();
    expect(seen.last, 'https secret-token /a');
    expect(res.finalUri, Uri.parse('https://media.example/a'));
  });

  test('finalUri is uri without a redirect', () async {
    connection.baseUrl = 'https://media.example';
    final res = await connection.request<Object>('/a');
    expect(res.finalUri, res.uri);
    final streamed = await connection.requestStream('/a', absoluteUrl: false);
    await streamed.stream.drain<void>();
    expect(streamed.finalUri, streamed.uri);
  });

  for (final code in [301, 302, 307, 308]) {
    test('a write is not sent again on a $code: the error says where the '
        'server is, without the query', () async {
      status = code;
      target = (_) => 'https://me:hunter2@media.example/login?key=s3cret#x';
      await expectLater(
        connection.request<Object>('/login', method: 'POST', data: {'a': 1}),
        throwsA(
          isA<PlexException>()
              .having((e) => e.statusCode, 'statusCode', code)
              .having(
                (e) => e.message,
                'message',
                allOf(
                  contains('$code'),
                  contains('POST'),
                  contains('https://media.example/login'),
                  isNot(contains('s3cret')),
                  isNot(contains('hunter2')),
                ),
              ),
        ),
      );
      expect(seen, hasLength(1));
    });
  }

  test('another host gets no token', () async {
    target = (_) => 'https://other.example/a';
    await connection.request<Object>('/a');
    expect(seen.last, 'https null /a');
  });

  test('the token does not go back from https to http', () async {
    target = (request) => request.uri.path == '/plain'
        ? 'https://media.example/end'
        : 'https://media.example/down';
    await connection.request<Object>('/a');
    expect(seen, [
      'http secret-token /a',
      'https secret-token /down',
      'http null /plain',
      'https null /end',
    ]);
  });

  test('only from port 80 to port 443 of the server', () {
    bool keeps(String from, String to) =>
        connection.keepsCredentialsOnRedirect(Uri.parse(from), Uri.parse(to));
    const server = 'http://media.example/a';
    expect(keeps(server, 'https://MEDIA.example/a'), isTrue);
    expect(keeps(server, 'https://media.example:8443/a'), isFalse);
    expect(keeps(server, 'https://sub.media.example/a'), isFalse);
    expect(keeps(server, 'http://media.example:443/a'), isFalse);
    expect(keeps('https://media.example/a', server), isFalse);
    expect(
      keeps('http://cdn.example/a', 'https://cdn.example/a'),
      isFalse,
      reason: 'not the server',
    );
    connection.baseUrl = 'http://media.example:8096';
    expect(
      keeps('http://media.example:8096/a', 'https://media.example/a'),
      isFalse,
    );
  });
}
