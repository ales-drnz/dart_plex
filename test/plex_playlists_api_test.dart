// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

(PlexClient, CapturingAdapter) _client() {
  final adapter = CapturingAdapter({
    'MediaContainer': {
      'size': 1,
      'Metadata': [
        {'ratingKey': '1', 'type': 'track', 'title': 'One'},
      ],
    },
  });
  final client = testClient(adapter);
  return (client, adapter);
}

void main() {
  group('playlists.items', () {
    test('without paging asks for the whole playlist', () async {
      final (client, adapter) = _client();
      final items = await client.playlists.items(playlistId: '42');

      expect(items, hasLength(1));
      final q = adapter.lastRequest!.uri.queryParameters;
      expect(adapter.lastRequest!.uri.path, '/playlists/42/items');
      expect(q.containsKey('X-Plex-Container-Start'), isFalse);
      expect(q.containsKey('X-Plex-Container-Size'), isFalse);
    });

    test('start and size travel as container paging', () async {
      final (client, adapter) = _client();
      await client.playlists.items(playlistId: '42', start: 0, size: 20);

      final q = adapter.lastRequest!.uri.queryParameters;
      expect(q['X-Plex-Container-Start'], '0');
      expect(q['X-Plex-Container-Size'], '20');
    });
  });

  group('playlists.create and addItems', () {
    late CapturingAdapter adapter;
    late PlexClient plex;

    /// What the app does while a request is under way, by its number.
    late Map<int, void Function()> during;

    /// The keys each request has sent.
    List<List<String>> sent() => [
      for (final r in adapter.requests)
        r.queryParameters['uri']!.split('/').last.split(','),
    ];

    setUp(() {
      during = {};
      adapter = CapturingAdapter();
      // Like PMS: every answer is the playlist with its count so far.
      adapter.respond = (_) {
        during[adapter.requests.length]?.call();
        final count = sent().expand((keys) => keys).length;
        return CannedResponse.json({
          'MediaContainer': {
            'Metadata': [
              {'ratingKey': '42', 'type': 'playlist', 'leafCount': count},
            ],
          },
        });
      };
      plex = testClient(adapter);
    });

    Future<PlexMetadata> create(List<String> keys) => plex.playlists.create(
      title: 'Mix',
      type: PlexMediaType.audio,
      machineIdentifier: 'm',
      itemRatingKeys: keys,
    );

    List<String> keysOf(int count, {int from = 1000}) => [
      for (var i = 0; i < count; i++) '${from + i}',
    ];

    test('without items sends an empty uri, which the server wants', () async {
      await create(const []);
      expect(adapter.requests.single.queryParameters['uri'], '');
    });

    test('2,000 keys go in one request, one more in a second', () async {
      await create(keysOf(2000));
      expect(adapter.requests, hasLength(1));
      adapter.requests.clear();

      final keys = keysOf(2001);
      final playlist = await create(keys);

      expect([for (final r in adapter.requests) r.method], ['POST', 'PUT']);
      expect(adapter.last!.uri.path, '/playlists/42/items');
      expect(sent().expand((group) => group), keys);
      expect(playlist.leafCount, 2001);
    });

    test('no address comes near 32 KB, however long the keys', () async {
      final keys = keysOf(3000, from: 100000000000000);
      await plex.playlists.addItems(
        playlistId: '42',
        machineIdentifier: 'm',
        itemRatingKeys: keys,
      );
      expect(sent().expand((group) => group), keys);
      for (final r in adapter.requests) {
        expect('${r.uri}'.length, lessThan(25000));
      }
    });

    test('an answer without the playlist is no error', () async {
      adapter.respond = (_) => CannedResponse(200, const []);
      await plex.playlists.addItems(
        playlistId: '42',
        machineIdentifier: 'm',
        itemRatingKeys: const ['1'],
      );
      expect(adapter.requests, hasLength(1));
    });

    test('no items to add send nothing', () async {
      await plex.playlists.addItems(
        playlistId: '42',
        machineIdentifier: 'm',
        itemRatingKeys: const [],
      );
      expect(adapter.requests, isEmpty);
    });

    test('another user between two groups stops it', () async {
      final stops = throwsA(
        isA<PlexException>().having((e) => e.type, 'type', PlexErrorType.state),
      );
      during[1] = () => plex.setToken('bob');
      await expectLater(create(keysOf(2001)), stops);
      expect(adapter.requests, hasLength(1));

      during[2] = () => plex.setToken('carol');
      await expectLater(
        plex.playlists.addItems(
          playlistId: '42',
          machineIdentifier: 'm',
          itemRatingKeys: keysOf(4001),
        ),
        stops,
      );
      expect(adapter.requests, hasLength(2));
    });
  });

  group('playlists.upload', () {
    test('names the section, and an empty answer is an empty list', () async {
      final adapter = CapturingAdapter()
        ..respond = (_) => CannedResponse(200, const []);
      final uploaded = await testClient(
        adapter,
      ).playlists.upload(path: '/srv/a.m3u', sectionId: '3', force: false);

      expect(uploaded, isEmpty);
      expect(adapter.last!.method, 'POST');
      expect(adapter.last!.uri.queryParameters, {
        'path': '/srv/a.m3u',
        'force': '0',
        'sectionID': '3',
      });
    });

    test('sends no section unless given', () async {
      final (client, adapter) = _client();
      expect(await client.playlists.upload(path: '/srv/a.m3u'), hasLength(1));
      expect(
        adapter.last!.uri.queryParameters.containsKey('sectionID'),
        isFalse,
      );
    });
  });

  group('playlists.generators', () {
    late CapturingAdapter adapter;
    late PlexClient plex;

    setUp(() {
      adapter = CapturingAdapter();
      plex = testClient(adapter);
    });

    void answer(Object? json) => adapter.responseBody = json;

    test('generators', () async {
      answer({
        'MediaContainer': {
          'PlayQueueGenerator': [
            {'id': 4, 'playlistID': 2, 'uri': 'library://x'},
          ],
        },
      });
      final g = await plex.playlists.generators(playlistId: '2');
      expect((g.single.id, g.single.playlistId), (4, 2));
      answer({'MediaContainer': <String, Object?>{}});
      await plex.playlists.generatorItems(
        playlistId: '2',
        generatorId: g.single.id,
      );
      expect(adapter.last!.uri.path, '/playlists/2/items/4/items');
    });
  });
}
