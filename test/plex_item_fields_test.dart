// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';
import '_helpers/fixtures.dart';

void main() {
  group('playlists', () {
    test('a recorded playlist says its type, and has a cover', () {
      final playlist = PlexMediaContainer.fromJson(
        realFixture('playlists'),
        'Metadata',
        PlexMetadata.fromJson,
      ).items.first;
      expect(playlist.smart, isFalse);
      expect(playlist.playlistType, PlexMediaType.audio);
      expect(playlist.thumb, isNull);
      expect(playlist.composite, '/playlists/646/composite/1791712840');

      final cover = testClient(CapturingAdapter()).images.transcodeUrl(
        sourcePath: playlist.composite!,
        width: 200,
        height: 200,
      );
      final uri = Uri.parse(cover);
      expect(uri.path, '/photo/:/transcode');
      expect(uri.queryParameters['url'], playlist.composite);
    });

    test('a smart playlist', () {
      for (final flag in [true, 1, '1']) {
        expect(PlexMetadata.fromJson({'smart': flag}).smart, isTrue);
      }
    });
  });

  group('durations', () {
    test('are the milliseconds of the server', () {
      final item = PlexMetadata.fromJson(const {
        'duration': 3030,
        'viewOffset': 1500,
      });
      expect(item.duration, const Duration(milliseconds: 3030));
      expect(item.viewOffset, const Duration(milliseconds: 1500));
    });

    test('are null when the server sends none', () {
      final item = PlexMetadata.fromJson(const {});
      expect(item.duration, isNull);
      expect(item.viewOffset, isNull);
    });
  });

  group('a film', () {
    final film = PlexMetadata.fromJson(const {
      'ratingKey': '12',
      'type': 'movie',
      'title': 'A film',
      'studio': 'A studio',
      'contentRating': 'PG-13',
      'audienceRating': 6.8,
      'tagline': 'One line.',
      'Guid': [
        {'id': 'imdb://tt0133093'},
        {'id': 'tmdb://603'},
        {'other': 1},
      ],
      'Media': [
        {
          'videoResolution': '1080',
          'Part': [
            {
              'Stream': [
                {'streamType': 1, 'index': 0, 'width': 1920, 'height': 804},
                {'streamType': 2, 'index': 1},
                {
                  'streamType': 3,
                  'index': 2,
                  'forced': true,
                  'hearingImpaired': true,
                },
                {'streamType': 3, 'key': '/library/streams/9'},
              ],
            },
          ],
        },
      ],
    });

    test('has its ratings, studio, tagline and external ids', () {
      expect(film.studio, 'A studio');
      expect(film.contentRating, 'PG-13');
      expect(film.audienceRating, 6.8);
      expect(film.tagline, 'One line.');
      expect(film.guids, ['imdb://tt0133093', 'tmdb://603']);
    });

    test('has the resolution of the file and of its video stream', () {
      expect(film.media.single.videoResolution, '1080');
      final video = film.media.single.parts.single.streams.first;
      expect((video.index, video.width, video.height), (0, 1920, 804));
      expect((video.isForced, video.isHearingImpaired), (false, false));
    });

    test('has the flags of its subtitles', () {
      final [_, _, embedded, external] = film.media.single.parts.single.streams;
      expect((embedded.isForced, embedded.isHearingImpaired), (true, true));
      expect(embedded.index, 2);
      expect(external.index, isNull);
    });

    test('an item without them has none', () {
      final item = PlexMetadata.fromJson(const {
        'Media': [<String, Object?>{}],
      });
      expect(item.guids, isEmpty);
      expect([
        item.studio,
        item.contentRating,
        item.audienceRating,
        item.tagline,
      ], everyElement(isNull));
      expect(item.media.single.videoResolution, isNull);
    });
  });

  group('the id of a marker', () {
    test('is read from Attributes, where PMS 1.43.6 puts it', () {
      final item = PlexMetadata.fromJson(const {
        'Marker': [
          {
            'type': 'bookmark',
            'startTimeOffset': 1000,
            'endTimeOffset': 2000,
            'Attributes': {'id': 7},
          },
        ],
      });
      expect(item.markers.single.id, 7);
    });

    test('is read from the marker itself too', () {
      expect(PlexMarker.fromJson(const {'id': 7}).id, 7);
      expect(
        PlexMarker.fromJson(const {
          'id': 7,
          'Attributes': {'id': 8},
        }).id,
        7,
      );
    });

    test('is null when the server sends none', () {
      expect(PlexMarker.fromJson(const {}).id, isNull);
      expect(PlexMarker.fromJson(const {'Attributes': {}}).id, isNull);
    });
  });

  test('the server sends a number for musicAnalysis', () {
    final info = PlexServerInfo.fromJson(
      realFixture('server_info')['MediaContainer']! as Map<String, Object?>,
    );
    expect(info.musicAnalysisValue, 2);
    // ignore: deprecated_member_use_from_same_package
    expect(info.musicAnalysis, isFalse);
    expect(PlexServerInfo.fromJson(const {}).musicAnalysisValue, isNull);
  });

  test('toString names the object', () {
    final track = PlexMetadata.fromJson(const {
      'ratingKey': '3',
      'type': 'track',
      'title': 'Track 1',
    });
    expect('$track', 'PlexMetadata(track 3, Track 1)');
    expect(
      '${PlexLibrarySection.fromJson(const {'key': '1', 'type': 'artist', 'title': 'Music'})}',
      'PlexLibrarySection(music 1, Music)',
    );
    expect(
      '${PlexHub.fromJson(const {
        'hubIdentifier': 'home.continue',
        'title': 'Continue',
        'Metadata': [<String, Object?>{}],
      })}',
      'PlexHub(home.continue, Continue, 1 items)',
    );
    expect(
      '${PlexMediaContainer(totalSize: 120, size: 1, items: [track])}',
      'PlexMediaContainer<PlexMetadata>(1 of 120)',
    );
    expect(
      '${const PlexTag(title: 'Rock', field: 'genre', id: 5)}',
      'PlexTag(genre 5, Rock)',
    );
    final session = PlexSession.fromJson(const {
      'ratingKey': '3',
      'type': 'track',
      'title': 'Track 1',
      'Session': {'id': 'abc'},
      'Player': {'product': 'Plexamp', 'title': 'Phone', 'address': '10.0.0.9'},
      'User': {'id': '1', 'title': 'someone@example.com'},
    });
    expect('$session', 'PlexSession(abc, Track 1, Plexamp on Phone)');
  });
}
