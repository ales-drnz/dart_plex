// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Regression tests for calls that the server took and then did something
/// else: each one was seen on PMS 1.43.2 or 1.43.6.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

void main() {
  late CapturingAdapter adapter;
  late PlexClient plex;

  setUp(() {
    adapter = CapturingAdapter(const {'MediaContainer': <String, Object?>{}});
    plex = testClient(adapter);
  });

  group('library.updateSectionItems never changes the whole section', () {
    Future<void> update({
      String? expression,
      List<PlexFilter> filters = const [],
      List<String>? ratingKeys,
      int? type,
    }) => plex.library.updateSectionItems(
      sectionId: '1',
      type: type,
      // ignore: deprecated_member_use_from_same_package
      filterExpression: expression,
      filters: filters,
      ratingKeys: ratingKeys,
      changes: {'title.value': 'New'},
    );

    // PMS drops a condition without a value, and changes every item.
    for (final expression in [
      'title=',
      'title=Blue,',
      'title=,Blue',
      'genre=1,,2',
    ]) {
      test('refuses "$expression"', () async {
        await expectLater(update(expression: expression), throwsArgumentError);
        expect(adapter.requests, isEmpty);
      });
    }

    test('refuses an empty filter value', () async {
      for (final filter in [
        PlexFilter.titleContains(''),
        PlexFilter.titleContains('Blue,'),
      ]) {
        await expectLater(update(filters: [filter]), throwsArgumentError);
      }
      expect(adapter.requests, isEmpty);
    });

    // PMS does not know these as filters, and changes every item.
    test('refuses ratingKey and firstCharacter as conditions', () async {
      await expectLater(update(expression: 'ratingKey=5'), throwsArgumentError);
      await expectLater(
        update(expression: 'firstCharacter=Q'),
        throwsArgumentError,
      );
      await expectLater(
        update(filters: [PlexFilter.firstCharacter('Q')]),
        throwsA(isA<PlexException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    // One of the two was dropped without a word.
    test('refuses a condition given twice in two ways', () async {
      await expectLater(
        update(expression: 'genre=1', filters: [PlexFilter.genre(2)]),
        throwsArgumentError,
      );
      await expectLater(
        update(expression: 'id=5', ratingKeys: ['6']),
        throwsArgumentError,
      );
      await expectLater(
        update(expression: 'type=9', type: 10),
        throwsArgumentError,
      );
      expect(adapter.requests, isEmpty);
    });
  });

  // PMS ignores `viewedAt>=` and `viewedAt<=` as names, and gives every play.
  // `viewedAt>=5` in a URL is the name `viewedAt>` with the value 5.
  test('sessions.history sends dates that the server reads', () async {
    await plex.sessions.history(mindate: 1000, maxdate: 2000);
    final query = adapter.last!.uri.queryParameters;
    expect(query['viewedAt>'], '1000');
    expect(query['viewedAt<'], '2000');
    expect(query.keys.where((k) => k.endsWith('=')), isEmpty);
  });

  // PMS ignores ?firstCharacter=T and lists the whole section.
  group('PlexFilter.firstCharacter', () {
    test('goes in the path, with the other conditions', () async {
      await plex.library.allByType(
        sectionId: '1',
        type: PlexMetadataType.album,
        filters: [PlexFilter.firstCharacter('#'), PlexFilter.genre(3)],
      );
      expect(
        adapter.last!.uri.toString(),
        contains('/library/sections/1/firstCharacter/%23?'),
      );
      expect(adapter.last!.uri.queryParameters, containsPair('genre', '3'));
      expect(
        adapter.last!.uri.queryParameters,
        isNot(contains('firstCharacter')),
      );
    });

    test('is refused where the server would ignore it', () async {
      await expectLater(
        plex.library.sectionCollections(
          sectionId: '1',
          filters: [PlexFilter.firstCharacter('T')],
        ),
        throwsA(isA<PlexException>()),
      );
      expect(adapter.requests, isEmpty);
    });
  });

  // With the url-safe alphabet, or with a slash as it is, PMS lists the root
  // of the disk.
  test('server.browse writes the path in the standard alphabet', () async {
    await plex.server.browse(path: '/data/音楽');
    expect(
      adapter.last!.uri.toString(),
      contains('/services/browse/L2RhdGEv6Z+z5qW9?'),
    );
    await plex.server.browse(path: '/x?');
    expect(adapter.last!.uri.toString(), contains('/services/browse/L3g%2F?'));
  });

  // /hubs/{identifier}/items answers 404.
  test('hubs.drill asks for an identifier as a parameter', () async {
    await plex.hubs.drill(hubKeyOrIdentifier: 'home.continue');
    expect(adapter.last!.uri.path, '/hubs/items');
    expect(adapter.last!.uri.queryParameters['identifier'], 'home.continue');
  });

  // PMS cuts the value at each comma, unless the comma is encoded twice.
  test('PlexItemChanges.removeTags keeps a comma inside a tag', () {
    expect(
      const PlexItemChanges(
        removeTags: {
          'mood': ['Slow, sad', '100% live'],
        },
      ).toArgs(),
      {'mood[].tag.tag-': 'Slow%2C%20sad,100%25%20live'},
    );
  });

  test('an exception hides a claim token', () {
    const e = PlexException(
      'POST /myplex/claim?token=claim-secret1 failed',
      path: '/myplex/claim?a=1&token=claim-secret1',
    );
    expect('$e ${e.message} ${e.path}', isNot(contains('secret1')));
  });

  test('search.library tells a person from an item', () async {
    adapter.respond = (_) => CannedResponse.json(const {
      'MediaContainer': {
        'SearchResult': [
          {
            'score': 0.52,
            'Directory': {
              'type': 'tag',
              'id': 103,
              'filter': 'actor=103',
              'tag': 'Someone',
            },
          },
          {
            'score': 0.5,
            'Metadata': {'ratingKey': '7', 'title': 'Film', 'type': 'movie'},
          },
        ],
      },
    });
    final [person, film] = await plex.search.library(query: 'x');
    expect(person.item, isNull);
    expect((person.tag?.field, person.tag?.id), ('actor', 103));
    expect(film.item?.title, 'Film');
    expect(film.tag, isNull);
  });

  test('preferences.setting reads the entries of a list', () async {
    adapter.respond = (_) => CannedResponse.json(const {
      'MediaContainer': {
        'Setting': [
          {
            'id': 'Order',
            'type': 'list',
            'elementType': 'text',
            'Item': [
              {'id': 'a', 'label': 'First', 'value': 'x', 'defaultValue': 'y'},
            ],
          },
        ],
      },
    });
    final entry = (await plex.preferences.setting(id: 'Order'))!.entries.single;
    expect((entry.id, entry.label, entry.value), ('a', 'First', 'x'));
  });

  test('server.agents has a name for each, and says which are whole', () async {
    adapter.respond = (_) => CannedResponse.json(const {
      'MediaContainer': {
        'Agent': [
          {'identifier': 'tv.plex.agents.movie', 'name': 'Plex Movie'},
          {'identifier': 'com.plexapp.agents.lyricfind', 'primary': false},
        ],
      },
    });
    final [movie, lyrics] = await plex.server.agents();
    expect((movie.name, movie.isPrimary), ('Plex Movie', true));
    expect(
      (lyrics.name, lyrics.isPrimary),
      ('com.plexapp.agents.lyricfind', false),
    );
  });

  test('requiredBandwidths is asked for and read', () async {
    adapter.respond = (_) => CannedResponse.json(const {
      'MediaContainer': {
        'Metadata': [
          {
            'ratingKey': '1',
            'Media': [
              {
                'Part': [
                  {'id': 1, 'requiredBandwidths': '60,55,49'},
                ],
              },
            ],
          },
        ],
      },
    });
    final page = await plex.library.allByType(
      sectionId: '1',
      type: PlexMetadataType.track,
      includeBandwidths: true,
    );
    expect(adapter.last!.uri.queryParameters['includeBandwidths'], '1');
    expect(page.items.single.media.single.parts.single.requiredBandwidths, [
      60,
      55,
      49,
    ]);
  });
}
