// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

/// A server that has every item but [missing], and answers them in the
/// order of their keys rather than the order asked.
CapturingAdapter _server({Set<String> missing = const {}}) => CapturingAdapter()
  ..respond = (request) {
    final asked = Uri.decodeComponent(request.uri.pathSegments.last).split(',');
    final found = asked.where((k) => !missing.contains(k)).toSet().toList()
      ..sort();
    if (found.isEmpty) return CannedResponse(404, const []);
    return CannedResponse.json({
      'MediaContainer': {
        'size': found.length,
        'Metadata': [
          for (final key in found) {'ratingKey': key, 'title': 'T$key'},
        ],
      },
    });
  };

void main() {
  Future<List<String>> keys(
    CapturingAdapter server,
    List<String> ratingKeys,
  ) async => [
    for (final item in await testClient(
      server,
    ).library.items(ratingKeys: ratingKeys))
      item.ratingKey,
  ];

  test('no keys: no items and no request', () async {
    final server = _server();
    expect(await keys(server, const []), isEmpty);
    expect(server.requests, isEmpty);
  });

  test('one request, in the order asked', () async {
    final server = _server();
    expect(await keys(server, ['5', '3', '4']), ['5', '3', '4']);
    expect(server.requests.single.uri.path, '/library/metadata/5,3,4');
  });

  test('a key given twice comes back twice, and is asked once', () async {
    final server = _server();
    expect(await keys(server, ['5', '3', '5']), ['5', '3', '5']);
    expect(server.requests.single.uri.path, '/library/metadata/5,3');
  });

  test('an item the server does not have is left out', () async {
    expect(await keys(_server(missing: {'3'}), ['5', '3', '4']), ['5', '4']);
    expect(await keys(_server(missing: {'3'}), ['3']), isEmpty);
  });

  test('250 keys: three requests, a group with none found included', () async {
    final all = [for (var i = 250; i > 0; i--) '$i'];
    final server = _server(missing: {...all.sublist(100, 200)});
    expect(await keys(server, all), [
      ...all.sublist(0, 100),
      ...all.sublist(200),
    ]);
    expect(
      [
        for (final r in server.requests)
          Uri.decodeComponent(r.uri.pathSegments.last).split(',').length,
      ],
      [100, 100, 50],
    );
  });

  test('an empty key is refused before anything is sent', () async {
    final server = _server();
    await expectLater(keys(server, ['5', '']), throwsArgumentError);
    expect(server.requests, isEmpty);
  });

  test('another failure is thrown', () async {
    final server = CapturingAdapter()
      ..respond = (_) => CannedResponse(500, const []);
    await expectLater(keys(server, ['5']), throwsA(isA<PlexException>()));
  });

  test('excludeElements and excludeFields travel', () async {
    final server = _server();
    await testClient(server).library.items(
      ratingKeys: ['5'],
      excludeElements: ['Media'],
      excludeFields: ['summary'],
    );
    final query = server.requests.single.queryParameters;
    expect(query, containsPair('excludeElements', 'Media'));
    expect(query, containsPair('excludeFields', 'summary'));
  });
}
