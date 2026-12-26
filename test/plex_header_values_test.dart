// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The identity and the token as headers: values a header cannot carry.
/// Against a real server, since a mock client takes any header. Runs in a
/// browser too (`dart test -p chrome`).
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

/// Answers every request with an identity, and reports the
/// `X-Plex-Device-Name` it came with (`null` when there is none).
const _server = r'''
import 'dart:io';
import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final server = await HttpServer.bind('127.0.0.1', 0);
  channel.sink.add(server.port);
  server.listen((request) {
    final answer = request.response;
    answer.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Headers',
          request.headers.value('access-control-request-headers') ?? '*')
      ..contentType = ContentType.json;
    if (request.method == 'GET') {
      channel.sink.add([request.headers.value('x-plex-device-name')]);
      answer.write('{"MediaContainer":{"machineIdentifier":"S"}}');
    }
    answer.close();
  });
  await channel.stream.drain<void>();
  await server.close(force: true);
}
''';

/// The port of a server that answers 401 to every request.
Future<int> _refusing() async {
  final channel = spawnHybridCode(r'''
import 'dart:io';
import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final server = await HttpServer.bind('127.0.0.1', 0);
  channel.sink.add(server.port);
  server.listen((request) {
    request.response
      ..statusCode = request.method == 'OPTIONS' ? 200 : 401
      ..headers.set('Access-Control-Allow-Origin', '*')
      ..headers.set('Access-Control-Allow-Headers',
          request.headers.value('access-control-request-headers') ?? '*')
      ..close();
  });
  await channel.stream.drain<void>();
  await server.close(force: true);
}
''');
  addTearDown(channel.sink.close);
  return (await channel.stream.first as num).toInt();
}

PlexCredentials _credentials(String deviceName, {String? model}) =>
    PlexCredentials(
      clientIdentifier: 'test-uuid',
      product: 'TestApp',
      version: '1.0.0',
      device: 'TestDevice',
      deviceName: deviceName,
      platform: 'Test',
      model: model,
    );

void main() {
  group('a device name on the wire', () {
    late Stream<Object?> messages;
    late String url;

    setUpAll(() async {
      final channel = spawnHybridCode(_server);
      addTearDown(channel.sink.close);
      messages = channel.stream.asBroadcastStream();
      final port = (await messages.first)! as num;
      url = 'http://127.0.0.1:${port.toInt()}';
    });

    for (final (name, sent) in [
      ("Alex's iPhone", "Alex's iPhone"),
      ('Nicolò', 'Nicolo'),
      ('Alex\u2019s iPhone', "Alex's iPhone"),
      ('Café \u{1F3B5} 客厅 TV', 'Cafe TV'),
      ('Living\nroom', 'Living room'),
      ('客厅', null),
    ]) {
      test('$name goes as $sent', () async {
        final plex = PlexClient(credentials: _credentials(name))
          ..connect(url, accessToken: 'tok');
        addTearDown(plex.close);
        final seen = messages.first;
        expect((await plex.server.identity()).machineIdentifier, 'S');
        expect(await seen, [sent]);
      });
    }
  });

  test('every other value is simplified the same way, and one with '
      'nothing left is not sent', () {
    final headers = const PlexCredentials(
      clientIdentifier: 'id-1',
      product: 'Łódź “Player”',
      version: '1.0–beta',
      device: 'Straße',
      deviceName: 'Nguyễn',
      platform: '安卓',
      platformVersion: '１４',
      clientProfileExtra: 'add-limitation(scope=x&value=é)',
      model: 'Model\u0000X',
      deviceVendor: 'Æsir…',
      marketplace: 'e\u0301tage',
    ).toHeaders();
    expect(headers, {
      'X-Plex-Client-Identifier': 'id-1',
      'X-Plex-Product': 'Lodz "Player"',
      'X-Plex-Version': '1.0-beta',
      'X-Plex-Device': 'Strasse',
      'X-Plex-Device-Name': 'Nguyen',
      'Accept': 'application/json',
      'X-Plex-Client-Profile-Extra': 'add-limitation(scope=x&value=e)',
      'X-Plex-Model': 'ModelX',
      'X-Plex-Device-Vendor': 'AEsir...',
      'X-Plex-Marketplace': 'etage',
    });
  });

  test('a plain value is left as it is, double spaces included', () {
    expect(
      _credentials('A  B ', model: '100% ~').toHeaders(),
      allOf(
        containsPair('X-Plex-Device-Name', 'A  B '),
        containsPair('X-Plex-Model', '100% ~'),
      ),
    );
  });

  group('a token a header cannot carry', () {
    final refused = throwsA(
      isA<PlexException>()
          .having((e) => e.type, 'type', PlexErrorType.state)
          .having((e) => '$e ${e.cause}', 'text', isNot(contains('SECRET'))),
    );
    late PlexClient plex;

    setUp(() {
      plex = PlexClient(credentials: _credentials('d'))
        ..connect('http://127.0.0.1:1', accessToken: 'old');
      addTearDown(plex.close);
    });

    for (final token in ['SECRET\n', 'SECRET\u2019', 'SECRETò']) {
      test('${token.codeUnits.last}: is refused before it is stored', () {
        expect(() => plex.setToken(token), refused);
        expect(() => plex.setAccountToken(token), refused);
        expect(
          () => plex.connect('http://127.0.0.1:2', accessToken: token),
          refused,
        );
        expect(plex.token, 'old');
        expect(plex.accountToken, 'old');
        expect(plex.baseUrl, 'http://127.0.0.1:1');
      });
    }

    test('is refused by an account call that takes one', () async {
      await expectLater(
        plex.account.registerJwtKey(
          key: await PlexDeviceKey.fromSeed(List.filled(32, 1)),
          token: 'SECRET\n',
        ),
        refused,
      );
    });

    test('is refused when the renewer of the app returns it', () async {
      final port = await _refusing();
      final client = PlexClient(
        credentials: _credentials('d'),
        tokenRenewer: (_) async => 'SECRET\n',
      )..connect('http://127.0.0.1:$port', accessToken: 'old');
      addTearDown(client.close);
      await expectLater(client.request<Object?>('/x'), refused);
    });

    test('is refused in the extra headers of a request', () async {
      await expectLater(
        plex.request<Object?>('/x', extraHeaders: {'x-plex-token': 'SECRET\n'}),
        refused,
      );
    });
  });

  // Simplified, `Телефон-Анны` and `Телефон-Ивана` would both go as `-`.
  test('a client identifier that a header cannot carry is refused', () async {
    for (final id in ['Телефон-Анны', 'id-é', 'id\n']) {
      final plex = PlexClient(
        credentials: testCredentials.copyWith(clientIdentifier: id),
        httpClient: CapturingAdapter(),
      )..connect('http://srv.test');
      addTearDown(plex.close);
      await expectLater(
        plex.server.identity(),
        throwsA(
          isA<PlexException>()
              .having((e) => e.type, 'type', PlexErrorType.state)
              .having((e) => e.message, 'message', contains('UUID')),
        ),
      );
    }
  });
}
