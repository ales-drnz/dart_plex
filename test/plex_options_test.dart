// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The options several methods share, and the calls whose effect cannot be
/// seen on the test server: those that need a tuner, a Plex Pass or a server
/// that is not claimed.
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';
import '_helpers/wire_calls.dart';

void main() {
  late CapturingAdapter adapter;
  late PlexClient plex;

  setUp(() {
    adapter = CapturingAdapter(const {'MediaContainer': <String, Object?>{}});
    plex = testClient(adapter);
  });

  void answer(Map<String, Object?> container) =>
      adapter.responseBody = {'MediaContainer': container};
  Map<String, String> query(String url) => Uri.parse(url).queryParameters;

  group('PlexTranscodeOptions', () {
    const options = PlexTranscodeOptions(
      directStream: false,
      audioChannels: 2,
      videoResolution: '1280x720',
      subtitles: PlexSubtitleMode.burn,
      normalizeLoudness: true,
      location: PlexNetworkLocation.cellular,
    );
    const sent = {
      'directStream': '0',
      'audioChannelCount': '2',
      'videoResolution': '1280x720',
      'subtitles': 'burn',
      'normalizeLoudness': '1',
      'location': 'cellular',
    };

    setUp(() => answer(const {'generalDecisionCode': 1001}));

    test('reach the decision and the URL alike', () async {
      final film = await plex.streaming.startVideoTranscode(
        ratingKey: '7',
        session: 's',
        options: options,
      );
      final song = await plex.streaming.startAudioTranscode(
        ratingKey: '7',
        session: 's',
        options: options,
      );
      for (final MapEntry(:key, :value) in sent.entries) {
        for (final request in adapter.requests) {
          expect(request.queryParameters[key], value, reason: key);
        }
        expect(query(film.url)[key], value, reason: key);
        expect(query(song.url)[key], value, reason: key);
      }
    });

    test('change nothing when they are empty', () async {
      await plex.streaming.startVideoTranscode(ratingKey: '7', session: 's');
      expect(adapter.last!.queryParameters['directStream'], '1');
      expect(adapter.last!.queryParameters, isNot(contains('subtitles')));
    });

    test('a parameter of the method wins, and params over both', () async {
      await plex.streaming.startVideoTranscode(
        ratingKey: '7',
        session: 's',
        directStream: true,
        options: options,
      );
      expect(adapter.last!.queryParameters['directStream'], '1');
      await plex.streaming.decisionUniversal(
        params: const {'directStream': '1'},
        options: options,
      );
      expect(adapter.last!.queryParameters['directStream'], '1');
      expect(adapter.last!.queryParameters['subtitles'], 'burn');
    });

    test('go with a download', () async {
      await plex.downloadQueue.add(
        queueId: 3,
        keys: const ['/library/metadata/1', '/library/metadata/2'],
        mediaIndex: 1,
        options: const PlexTranscodeOptions(videoBitrateKbps: 2000),
      );
      expect(adapter.last!.queryParameters, {
        'keys': '/library/metadata/1,/library/metadata/2',
        'mediaIndex': '1',
        'videoBitrate': '2000',
      });
    });

    test('startSubtitleTranscode asks for a file of the format', () async {
      final subtitles = await plex.streaming.startSubtitleTranscode(
        ratingKey: '7',
        session: 's',
        format: 'ass',
        offsetSeconds: 30,
      );
      expect(
        adapter.requests.single.uri.path,
        '/video/:/transcode/universal/decision',
        reason: 'the server wants one first',
      );
      expect(
        Uri.parse(subtitles.url).path,
        '/video/:/transcode/universal/subtitles',
      );
      for (final q in [query(subtitles.url), adapter.last!.queryParameters]) {
        expect(q, containsPair('path', '/library/metadata/7'));
        expect(q, containsPair('offset', '30'));
        expect(q, containsPair('subtitles', 'sidecar'));
        expect(q, contains('X-Plex-Client-Identifier'));
        expect(q['X-Plex-Client-Profile-Extra'], contains('container=ass'));
      }
    });
  });

  group('PlexItemChanges', () {
    test('writes the names the server reads', () {
      const changes = PlexItemChanges(
        fields: {'title': 'New', 'summary': null},
        lock: {'title'},
        unlock: {'summary'},
        addTags: {
          'genre': ['Jazz', 'Rock, slow'],
        },
        removeTags: {
          'mood': ['Sad', 'Calm'],
          'style': [],
        },
        clearTags: {'label'},
        artistTitle: 'Nina Simone',
        albumId: '9',
      );
      expect(changes.toArgs(), {
        'title.value': 'New',
        'summary.value': '',
        'title.locked': 1,
        'summary.locked': 0,
        'genre[0].tag.tag': 'Jazz',
        'genre[1].tag.tag': 'Rock, slow',
        'mood[].tag.tag-': 'Sad,Calm',
        'label[].tag': '',
        'artist.title.value': 'Nina Simone',
        'album.title.id': '9',
      });
    });
  });

  group('PlexItemOptions', () {
    test('sends the flags that are on, and reads what they add', () async {
      answer({
        'Metadata': [
          {
            'ratingKey': '7',
            'type': 'show',
            'title': 'A show',
            'Extras': {
              'Metadata': [
                {'ratingKey': '8', 'type': 'clip', 'title': 'Trailer'},
              ],
            },
            'Related': {
              'Hub': [
                {'title': 'More like this', 'hubIdentifier': 'similar'},
              ],
            },
            // One entry comes as the object itself.
            'OnDeck': {
              'Metadata': {
                'ratingKey': '9',
                'type': 'episode',
                'title': 'Next',
              },
            },
            'Review': [
              {'tag': 'A critic', 'text': 'Good', 'source': 'A paper'},
            ],
            'Preferences': {
              'Setting': [
                {'id': 'episodeSort', 'type': 'int', 'value': -1},
              ],
            },
            'Media': [
              {
                'Part': [
                  {'id': 1, 'exists': true, 'accessible': '0'},
                  {'id': 2},
                ],
              },
            ],
          },
        ],
      });
      final item = (await plex.library.item(
        ratingKey: '7',
        options: const PlexItemOptions(
          includeExtras: true,
          checkFiles: true,
          asyncAugmentMetadata: true,
          augmentCount: 2,
        ),
      ))!;
      expect(
        adapter.last!.queryParameters,
        allOf(
          containsPair('includeExtras', '1'),
          containsPair('checkFiles', '1'),
          containsPair('augmentCount', '2'),
          isNot(contains('includeRelated')),
        ),
      );
      expect(item.extras.single.title, 'Trailer');
      expect(item.related.single.title, 'More like this');
      expect(item.onDeck!.title, 'Next');
      expect(item.reviews.single.author, 'A critic');
      expect(item.preferences.single.id, 'episodeSort');
      expect(item.popularLeaves, isEmpty);
      final [first, second] = item.media.single.parts;
      expect((first.exists, first.accessible), (true, false));
      expect((second.exists, second.accessible), (null, null));
    });
  });

  test('a composite cover takes flat parameters', () {
    final url = plex.library.sectionCompositeImageUrl(
      sectionId: '1',
      updatedAt: 5,
      options: const PlexCompositeOptions(columns: 3, repeat: false),
    );
    expect(query(url), containsPair('cols', '3'));
    expect(query(url), containsPair('repeat', '0'));
  });

  test('searchUri holds a whole search in one address', () {
    final uri = PlexPlaylistsApi.searchUri(
      machineIdentifier: 'm',
      sectionId: '3',
      type: PlexMetadataType.track,
      filters: [PlexFilter.titleContains('a & b'), PlexFilter.yearAfter(2009)],
      sort: PlexSort.addedAt.desc,
      limit: 10,
    );
    expect(uri, startsWith('server://m/com.plexapp.plugins.library/library/'));
    expect(Uri.splitQueryString(uri.split('?').last), {
      'type': '10',
      'sort': 'addedAt:desc',
      'limit': '10',
      'title': 'a & b',
      'year>>': '2009',
    });
  });

  group('play queues', () {
    test('take a playlist or a uri, not both and not neither', () async {
      await plex.playQueues.create(type: PlexMediaType.audio, playlistId: '4');
      expect(adapter.last!.queryParameters, containsPair('playlistID', '4'));
      expect(adapter.last!.queryParameters, isNot(contains('uri')));
      for (final call in [
        () => plex.playQueues.create(type: PlexMediaType.audio),
        () => plex.playQueues.create(
          type: PlexMediaType.audio,
          uri: 'x',
          playlistId: '4',
        ),
      ]) {
        await expectLater(call(), throwsArgumentError);
      }
    });
  });

  group('what the test server cannot show, on the wire', () {
    testWireCalls([
      (
        'server.claim',
        (p) => p.server.claim(token: 'claim-x'),
        'POST',
        '/myplex/claim',
        {'token': 'claim-x'},
      ),
      // Never sent to a real server: it signs the server out.
      (
        'server.unclaim',
        (p) => p.server.unclaim(),
        'DELETE',
        '/myplex/account',
        {},
      ),
      (
        'server.refreshFeatures',
        (p) => p.server.refreshFeatures(),
        'PUT',
        '/myplex/refreshFeatures',
        {},
      ),
      (
        'server.refreshReachability',
        (p) => p.server.refreshReachability(),
        'PUT',
        '/myplex/refreshReachability',
        {},
      ),
      (
        'library.analyzeLoudness',
        (p) => p.library.analyzeLoudness(ids: '7', force: true),
        'PUT',
        '/library/metadata/7/analyzeLoudness',
        {'force': '1', 'manual': '0'},
      ),
      (
        'library.augmentation',
        (p) => p.library.augmentation(augmentationId: 'a', wait: true),
        'GET',
        '/library/metadata/augmentations/a',
        {'wait': '1'},
      ),
      (
        'hubs.popularInLibraries',
        (p) => p.hubs.popularInLibraries(sectionIds: ['1', '2'], count: 5),
        'GET',
        '/hubs/popularInLibraries',
        {'count': '5', 'contentDirectoryID': '1,2'},
      ),
      (
        'transcoder.triggerFallback',
        (p) => p.transcoder.triggerFallback(
          transcodeType: 'video',
          session: 'phone-1',
        ),
        'POST',
        '/video/:/transcode/universal/fallback',
        {'session': 'phone-1'},
      ),
      (
        'liveTv.sessions',
        (p) => p.liveTv.sessions(dvrId: '3', channelId: '6'),
        'GET',
        '/livetv/sessions',
        {'dvrId': '3', 'channel': '6'},
      ),
      (
        'providers.updateMetadataProvider',
        (p) => p.providers.updateMetadataProvider(id: 6, uri: 'https://a.test'),
        'PUT',
        '/media/providers/metadata/6',
        {'uri': 'https://a.test'},
      ),
      (
        'playlists.updateGenerator',
        (p) => p.playlists.updateGenerator(
          playlistId: '5',
          generatorId: 2,
          item: {
            'title': 'Phone',
            'Policy': {'scope': 'all'},
          },
        ),
        'PUT',
        '/playlists/5/items/2',
        {'Item[title]': 'Phone', 'Item[Policy][scope]': 'all'},
      ),
    ]);

    test('dvrs.create repeats the device', () async {
      await plex.dvrs.create(lineup: 'l', devices: ['a', 'b'], language: 'eng');
      expect(adapter.last!.method, 'POST');
      expect(adapter.last!.queryParametersAll['device'], ['a', 'b']);
    });

    test('claimPin reads the PIN, and null while there is none', () async {
      adapter.responseBody = {
        'PIN': {'size': 1, 'code': 'ABCD', 'clientID': 'm'},
      };
      final pin = await plex.server.claimPin();
      expect((pin!.code, pin.machineIdentifier), ('ABCD', 'm'));
      adapter.respond = (_) => CannedResponse(503, const []);
      expect(await plex.server.claimPin(), isNull);
      adapter.respond = (_) => CannedResponse(401, const []);
      await expectLater(plex.server.claimPin(), throwsA(isA<PlexException>()));
    });

    test('claim answers what the server is now', () async {
      adapter.responseBody = {
        'MyPlex': {'username': 'someone', 'signInState': 'ok'},
      };
      final status = await plex.server.claim(token: 'claim-x');
      expect(status.username, 'someone');
    });

    test('the guide provider of a DVR', () async {
      answer({
        'Channel': [
          {
            'id': 'a',
            'gridKey': 'g',
            'vcn': '6.1',
            'isHd': '1',
            'title': 'One',
          },
        ],
      });
      final channels = await plex.epg.providerChannels(
        identifier: 'cloud',
        deviceId: '11',
        genre: 'news',
      );
      expect(
        adapter.last!.uri.path,
        '/tv.plex.providers.epg.cloud:11/lineups/dvr/channels',
      );
      expect(adapter.last!.queryParameters, {'genre': 'news'});
      final channel = channels.single;
      expect((channel.gridKey, channel.number, channel.hd), ('g', '6.1', true));

      answer({
        'Type': [
          {'key': '/k', 'title': 'All Channels', 'type': 'mixed'},
        ],
      });
      final types = await plex.epg.watchNowTypes(
        identifier: 'cloud',
        deviceId: '11',
      );
      expect(types.single.title, 'All Channels');

      answer({
        'Metadata': [
          {'ratingKey': '1', 'type': 'movie', 'title': 'On now'},
        ],
      });
      final grid = await plex.epg.grid(
        identifier: 'cloud',
        deviceId: '11',
        channelGridKey: 'g',
        date: DateTime(2026, 1, 5),
      );
      expect(grid.single.title, 'On now');
      expect(adapter.last!.queryParameters, {
        'channelGridKey': 'g',
        'date': '2026-01-05',
      });
      final now = await plex.epg.watchNow(identifier: 'cloud', deviceId: '11');
      expect(now.single.title, 'On now');
      expect(adapter.last!.uri.path, endsWith(':11/watchnow/all'));
    });
  });

  test('updateSettings sends a JSON body of the settings', () async {
    await plex.preferences.updateSettings({
      'FriendlyName': 'Living room',
      'ButlerSchedule': {'start': 2, 'end': 5},
    });
    expect(adapter.last!.method, 'PATCH');
    expect(adapter.last!.uri.path, '/:/settings');
    expect(adapter.last!.json, {
      'FriendlyName': 'Living room',
      'ButlerSchedule': {'start': 2, 'end': 5},
    });
  });

  test('timeline sends what the player has to tell', () async {
    await plex.playback.timeline(
      ratingKey: '7',
      playState: PlexPlayState.playing,
      timeMs: 1000,
      durationMs: 5000,
      updated: DateTime.utc(2026),
      offline: true,
      timeStalled: const Duration(seconds: 3),
      bandwidthKbps: 9000,
      buffered: const Duration(minutes: 1),
    );
    expect(
      adapter.last!.queryParameters,
      allOf(
        containsPair('updated', '1767225600'),
        containsPair('offline', '1'),
        containsPair('timeStalled', '3'),
        containsPair('bandwidth', '9000'),
        containsPair('bufferedTime', '60'),
        isNot(contains('bufferedSize')),
      ),
    );
  });
}
