// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// A certificate the device does not trust, against a real TLS server.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/src/plex_connection.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

const _credentials = testCredentials;

/// A self-signed certificate for `localhost` made for this test, valid
/// for a hundred years.
String _pem(String kind, String body) =>
    '-----BEGIN $kind-----\n$body-----END $kind-----\n';

const _certificate =
    'MIIBXTCCAQSgAwIBAgIUdtCSsvKyt5oM+WJa9HndQRVxVRYwCgYIKoZIzj0EAwIw\n'
    'FDESMBAGA1UEAwwJbG9jYWxob3N0MCAXDTI2MTIyNjE4MTMyMFoYDzIxMjYxMjAy\n'
    'MTgxMzIwWjAUMRIwEAYDVQQDDAlsb2NhbGhvc3QwWTATBgcqhkjOPQIBBggqhkjO\n'
    'PQMBBwNCAAQrJ2Ia0tGA9JWgljk2tqPd9a4iW1EsifehExUyTDXGWn6UWYFEARso\n'
    'MV6CMG4IUy1i9cGrggT8eH0026qlu0tHozIwMDAdBgNVHQ4EFgQUMW3Yduqti5xg\n'
    'JilIVWH5Q6jta7cwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNHADBEAiAa\n'
    '7ClCqPofQ8UzMD7FtKk5qxRz4SsSTQb+pYPW6+1GTgIgPHE3+gBVaRFv5kbuOI5D\n'
    'QiPwYZZoym8TXzh8ZeUIKXo=\n';

const _key =
    'MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgqH4FSka1d7GF16ZC\n'
    'nI6qOr+wl+fRYzXf/sasehIW70ehRANCAAQrJ2Ia0tGA9JWgljk2tqPd9a4iW1Es\n'
    'ifehExUyTDXGWn6UWYFEARsoMV6CMG4IUy1i9cGrggT8eH0026qlu0tH\n';

void main() {
  late ServerSocket server;
  late int connections;

  /// What the server does with a connection.
  late void Function(Socket socket) serve;

  setUp(() async {
    connections = 0;
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((socket) {
      connections++;
      serve(socket);
    });
  });

  tearDown(() => server.close());

  Future<PlexException> ask() async {
    final connection = PlexConnection(
      credentials: _credentials,
      retryPolicy: const PlexRetryPolicy(
        initialDelay: Duration(milliseconds: 1),
      ),
    )..baseUrl = 'https://127.0.0.1:${server.port}';
    addTearDown(connection.close);
    try {
      await connection.request<Object>('/');
    } on PlexException catch (e) {
      return e;
    }
    throw StateError('the call succeeded');
  }

  test('is told apart, and not tried again', () async {
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(_pem('CERTIFICATE', _certificate)))
      ..usePrivateKeyBytes(utf8.encode(_pem('PRIVATE KEY', _key)));
    serve = (socket) => unawaited(
      SecureSocket.secureServer(
        socket,
        context,
      ).then<void>((s) => s.destroy(), onError: (Object _) {}),
    );
    final e = await ask();
    expect(e.isCertificateError, isTrue);
    expect(e.type, PlexErrorType.connection);
    expect(e.isTransient, isTrue);
    expect(connections, 1);
  });

  test('is not a handshake that broke off, which is tried again', () async {
    serve = (socket) => socket.destroy();
    final e = await ask();
    expect(e.isCertificateError, isFalse);
    expect(e.type, PlexErrorType.connection);
    expect(connections, 3);
  });

  test('an answer of the server is never one', () {
    const e = PlexException(
      'HTTP 401',
      type: PlexErrorType.auth,
      statusCode: 401,
      cause: HandshakeException('CERTIFICATE_VERIFY_FAILED'),
    );
    expect(e.isCertificateError, isFalse);
  });
}
