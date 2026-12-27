// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// An address with a password in it (`http://user:password@host`): no
/// error shows the password.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

void main() {
  PlexConnection connect(MockClientHandler answer) {
    final connection = PlexConnection(
      credentials: _credentials,
      httpClient: MockClient(answer),
    )..baseUrl = 'https://me:hunter2@media.example/sub';
    addTearDown(connection.close);
    return connection;
  }

  Future<PlexException> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on PlexException catch (e) {
      return e;
    }
    throw StateError('the call succeeded');
  }

  test('a refused request names the host without the password', () async {
    final connection = connect((_) async => http.Response('', 500));
    final e = await failureOf(connection.request<Object>('/a?b=c'));
    expect(e.path, 'https://REDACTED@media.example/sub/a?b=c');
    expect('$e', isNot(contains('hunter2')));
  });

  test('nor does the text of a lost connection', () async {
    final connection = connect(
      (request) => throw http.ClientException(
        'Connection closed, uri=${request.url}',
        request.url,
      ),
    );
    final e = await failureOf(connection.request<Object>('/a'));
    expect(e.message, contains('uri=https://REDACTED@media.example/sub/a'));
    expect('$e', isNot(contains('hunter2')));
  });

  test('nor does a password with a slash or a # in it', () {
    for (final password in ['hun/ter2', 'hun#ter2', 'hun?ter2']) {
      final e = PlexException(
        'uri=http://bob:$password@media.example/a',
        path: 'http://bob:$password@media.example/a',
      );
      expect(e.path, 'http://REDACTED@media.example/a');
      expect(e.message, 'uri=http://REDACTED@media.example/a');
    }
    for (final plain in [
      'http://media.example:8096/Users/a@b.example',
      'http://[2001:db8::2]:8096/Users/a@b.example',
    ]) {
      expect(PlexException('', path: plain).path, plain);
    }
  });

  test('a long text full of what looks like one is read at once', () {
    final e = PlexException('://a:b' * 10000);
    final watch = Stopwatch()..start();
    expect(e.message, hasLength(60000));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('an address with an @ after the host is shown as it is', () async {
    const e = PlexException('x', path: 'https://media.example/a@b?c=d@e');
    expect(e.path, 'https://media.example/a@b?c=d@e');
  });

  for (final url in [
    'me:hunter2@media.example:8096',
    'ftp://me:hunter2@media.example',
    'https://me:hunter2/x@media.example',
    'http://me:hunter2@',
  ]) {
    test('nor does refusing $url as a server URL', () {
      final connection = connect((_) async => http.Response('', 500));
      expect(
        () => connection.baseUrl = url,
        throwsA(
          isA<PlexException>()
              .having((e) => e.type, 'type', PlexErrorType.state)
              .having((e) => '$e', 'text', isNot(contains('hunter2')))
              .having((e) => '$e', 'text', contains('REDACTED@')),
        ),
      );
    });
  }

  for (final password in [
    '/hunter2',
    '#hunter2',
    r'\hunter2',
    '1/hunter2',
    'p@ss/hunter2',
    'p@ss?hunter2',
  ]) {
    test('a server URL with the password $password is refused', () {
      final connection = connect((_) async => http.Response('', 500));
      expect(
        () => connection.baseUrl = 'http://me:$password@media.example:8096',
        throwsA(
          isA<PlexException>()
              .having((e) => e.type, 'type', PlexErrorType.state)
              .having((e) => '$e', 'text', isNot(contains('hunter2'))),
        ),
      );
    });
  }

  test('a password written as a URL wants it is taken', () {
    final connection = connect((_) async => http.Response('', 500));
    const url = 'http://me:p%40ss%2Fw%23@media.example:8096/sub';
    connection.baseUrl = url;
    expect(connection.baseUrl, url);
  });
}
