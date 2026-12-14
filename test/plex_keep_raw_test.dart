// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

@TestOn('vm')
library;

import 'dart:convert';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _credentials = PlexCredentials(
  clientIdentifier: 'c',
  product: 'p',
  version: '1',
  device: 'd',
  deviceName: 'd',
  platform: 'Test',
);

PlexClient _client({int jsonIsolateThreshold = 50 * 1024}) {
  final plex = PlexClient(
    credentials: _credentials,
    httpClient: MockClient(
      (_) async => http.Response(
        jsonEncode({
          'MediaContainer': {'machineIdentifier': 's', 'version': '1.43.6'},
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ),
    jsonIsolateThreshold: jsonIsolateThreshold,
  )..connect('http://server.test', accessToken: 't');
  addTearDown(plex.close);
  return plex;
}

void main() {
  tearDown(() => PlexClient.keepRaw = false);

  test('models keep no raw by default', () async {
    expect(PlexClient.keepRaw, isFalse);
    final info = await _client().server.identity();
    expect(info.machineIdentifier, 's');
    expect(info.raw, isNull);
  });

  test('keepRaw keeps the decoded body', () async {
    PlexClient.keepRaw = true;
    final info = await _client().server.identity();
    expect(info.raw, isNotNull);
    expect(info.machineIdentifier, 's');
  });

  test('keepRaw reaches the isolate a large answer is parsed on', () async {
    final background = _client(jsonIsolateThreshold: 0);
    expect((await background.server.identity()).raw, isNull);
    PlexClient.keepRaw = true;
    expect((await background.server.identity()).raw, isNotNull);
  });

  test('keepRaw counts as it was when the request started', () async {
    final c = _client();
    PlexClient.keepRaw = true;
    final kept = c.server.identity();
    PlexClient.keepRaw = false;
    final dropped = c.server.identity();
    expect((await kept).raw, isNotNull);
    expect((await dropped).raw, isNull);
    expect(PlexClient.keepRaw, isFalse);
  });
}
