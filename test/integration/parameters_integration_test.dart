// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

@Tags(['integration'])
@TestOn('vm')
library;

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

import '_fixture.dart';

/// The parameters whose effect only a real server shows: each test checks
/// that the answer changes with it, as PMS answers 200 to a parameter it
/// ignores too. The suite makes a movie section of its own and removes it.
void main() {
  const name = 'dart_plex parameters it';

  group('parameters', () {
    late PlexClient plex;
    late String movies;
    late String rich;
    late String test_;
    late String music;
    late List<PlexMetadata> tracks;
    late bool hasSettings;
    late String machine;

    Future<List<String>> titles({
      List<PlexFilter> filters = const [],
      bool includeCollections = false,
    }) async => [
      for (final m in (await plex.library.allByType(
        sectionId: movies,
        type: PlexMetadataType.movie,
        filters: filters,
        includeCollections: includeCollections,
      )).items)
        m.title,
    ];

    setUpAll(() async {
      PlexClient.keepRaw = true;
      plex = plexFromCache();
      machine = PlexBootstrapCache.load().machineIdentifier;
      await plex.library.addSection(
        name: name,
        type: PlexLibraryType.movie,
        scanner: 'Plex Movie',
        agent: 'tv.plex.agents.none',
        language: 'xn',
        locations: const ['/data/Movies'],
      );
      final sections = await plex.library.sections();
      movies = sections.firstWhere((s) => s.title == name).id;
      music = sections.firstWhere((s) => s.title == 'Music').id;
      tracks = (await plex.library.allByType(
        sectionId: music,
        type: PlexMetadataType.track,
        sort: PlexSort.titleSort,
      )).items;
      hasSettings = await plex.preferences
          .settings()
          .then((_) => true)
          .onError<PlexException>((e, _) => false);
      // The scan is asynchronous, and reads the streams after the file.
      for (var i = 0; i < 90; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        final found = (await plex.library.allByType(
          sectionId: movies,
          type: PlexMetadataType.movie,
        )).items;
        if (found.length < 2) continue;
        rich = found.firstWhere((m) => m.title.startsWith('Rich')).ratingKey;
        test_ = found.firstWhere((m) => m.title.startsWith('Test')).ratingKey;
        final film = (await plex.library.item(ratingKey: rich))!;
        if (film.thumb != null &&
            film.media.expand((m) => m.parts).expand((p) => p.streams).length ==
                5) {
          return;
        }
      }
      fail('the movie section never listed the films');
    });

    tearDownAll(() async {
      for (final s in await plex.library.sections()) {
        if (s.title == name) await plex.library.deleteSection(sectionId: s.id);
      }
    });

    test('updateSectionItems changes the items chosen and no other', () async {
      Future<(String?, String?)> studios() async => (
        (await plex.library.item(ratingKey: rich))!.studio,
        (await plex.library.item(ratingKey: test_))!.studio,
      );
      Future<void> set(
        String studio, {
        List<PlexFilter> filters = const [],
        List<String>? ratingKeys,
        String? expression,
      }) => plex.library.updateSectionItems(
        sectionId: movies,
        type: PlexMetadataType.movie.value,
        filters: filters,
        ratingKeys: ratingKeys,
        // ignore: deprecated_member_use_from_same_package
        filterExpression: expression,
        changes: PlexItemChanges(fields: {'studio': studio}).toArgs(),
      );

      await set('A', ratingKeys: [rich]);
      expect(await studios(), ('A', null));
      await set('B', filters: [PlexFilter.titleContains('Test')]);
      expect(await studios(), ('A', 'B'));
      await set('C', expression: 'title=Rich');
      expect(await studios(), ('C', 'B'));
      await set('D');
      expect(await studios(), ('D', 'D'));
    });

    test('PlexItemChanges adds, removes and clears tags', () async {
      Future<List<String>> genres() async =>
          (await plex.library.item(ratingKey: rich))!.genres;
      Future<void> change(PlexItemChanges changes) =>
          plex.library.updateSectionItems(
            sectionId: movies,
            type: PlexMetadataType.movie.value,
            ratingKeys: [rich],
            changes: changes.toArgs(),
          );
      await change(
        const PlexItemChanges(
          addTags: {
            'genre': ['Alpha', 'Beta, slow', 'Gamma'],
          },
        ),
      );
      expect(await genres(), unorderedEquals(['Alpha', 'Beta, slow', 'Gamma']));
      await change(
        const PlexItemChanges(
          removeTags: {
            'genre': ['Alpha', 'Beta, slow'],
          },
        ),
      );
      expect(await genres(), ['Gamma']);
      await change(const PlexItemChanges(clearTags: {'genre'}));
      expect(await genres(), isEmpty);
    });

    test('firstCharacter lists the titles under one letter', () async {
      Future<int> under(String letter) => plex.library.countByType(
        sectionId: movies,
        type: PlexMetadataType.movie,
        filters: [PlexFilter.firstCharacter(letter)],
      );
      final all = await titles();
      expect(all, hasLength(2));
      final letters = await plex.library.firstCharacters(
        sectionId: movies,
        type: PlexMetadataType.movie,
      );
      expect(letters, hasLength(2));
      for (final letter in letters) {
        expect(await under(letter.title), 1);
      }
      expect(await under('Q'), 0);
    });

    test('allByType adds the bandwidth that a file needs', () async {
      Future<List<int>> read({required bool wanted}) async =>
          (await plex.library.allByType(
            sectionId: music,
            type: PlexMetadataType.track,
            includeBandwidths: wanted,
          )).items.first.media.first.parts.first.requiredBandwidths;
      expect(await read(wanted: false), isEmpty);
      // Empty too on a server that has not analysed the files yet.
      expect(
        await read(wanted: true),
        anyOf(isEmpty, everyElement(isPositive)),
      );
    });

    test('a hub opens by its identifier', () async {
      final hub = (await plex.hubs.forSection(
        sectionId: music,
      )).firstWhere((h) => h.items.isNotEmpty);
      final items = await plex.hubs.drill(
        hubKeyOrIdentifier: hub.hubIdentifier,
      );
      expect(items, isNotEmpty);
    });

    test('a command for a player that is not there is notFound', () async {
      final players = await plex.players.list();
      expect(players.map((p) => p.id), isNot(contains('nobody')));
      await expectLater(
        plex.players.pause(playerId: 'nobody'),
        throwsA(
          isA<PlexException>().having((e) => e.isNotFound, 'isNotFound', true),
        ),
      );
    });

    test('the logs come as a ZIP file', () async {
      final res = await plex.requestBytes(plex.server.diagnosticsLogsUrl());
      expect(res.data!.take(2), 'PK'.codeUnits);
    });

    test('the lists of codecs and languages, with their filters', () async {
      List<String> names(List<PlexTag> tags) => [for (final t in tags) t.title];
      final audio = await plex.library.audioCodecs(sectionId: movies);
      expect(audio, hasLength(2));
      expect(
        await plex.library.audioCodecs(
          sectionId: movies,
          filters: [PlexFilter.titleContains('Test')],
        ),
        isEmpty,
        reason: 'that film has no sound',
      );
      expect(await plex.library.videoCodecs(sectionId: movies), hasLength(1));
      expect(await plex.library.audioLayouts(sectionId: movies), isNotEmpty);
      final languages = await plex.library.audioLanguages(sectionId: movies);
      expect(names(languages), containsAll(['English', startsWith('Italian')]));
      expect(
        await plex.library.subtitleCodecs(sectionId: movies),
        hasLength(2),
      );
      expect(
        names(await plex.library.subtitleLanguages(sectionId: movies)),
        containsAll(['English', startsWith('Italian')]),
      );
      expect(
        await titles(
          filters: [
            PlexFilter.audioCodec(['ac3']),
          ],
        ),
        [startsWith('Rich')],
      );
    });

    test('all, firstCharacters and sectionCollections narrow', () async {
      final all = await plex.library.all(
        type: PlexMetadataType.movie,
        filters: [PlexFilter.titleContains('Rich')],
      );
      expect(all.map((m) => m.title), everyElement(contains('Rich')));
      expect(all, isNotEmpty);
      final one = await plex.library.all(
        type: PlexMetadataType.track,
        sort: PlexSort.titleSort.desc,
        size: 1,
      );
      expect(one.single.title, tracks.last.title);
      expect(
        await plex.library.firstCharacters(sectionId: movies),
        hasLength(2),
      );
      expect(
        await plex.library.firstCharacters(
          sectionId: movies,
          filters: [PlexFilter.titleContains('Rich')],
        ),
        hasLength(1),
      );

      final made = await plex.collections.create(
        sectionId: movies,
        title: 'It collection',
        type: PlexMetadataType.movie,
        seedUri:
            'server://$machine/com.plexapp.plugins.library/library/metadata/$rich',
      );
      final id = made.ratingKey;
      addTearDown(() => plex.collections.delete(collectionId: id));
      Future<int> collections(String title) async =>
          (await plex.library.sectionCollections(
            sectionId: movies,
            filters: [PlexFilter.titleContains(title)],
          )).length;
      expect(await collections('It coll'), 1);
      expect(await collections('zzz'), 0);
      expect(await titles(), isNot(contains('It collection')));
      expect(await titles(includeCollections: true), contains('It collection'));
    });

    test('PlexItemOptions add to an item', () async {
      final plain = (await plex.library.item(ratingKey: rich))!;
      expect(plain.media.single.parts.single.exists, isNull);
      final full = (await plex.library.item(
        ratingKey: rich,
        options: const PlexItemOptions(
          includeExtras: true,
          includeRelated: true,
          checkFiles: true,
        ),
      ))!;
      expect(full.media.single.parts.single.exists, isTrue);
      expect(full.media.single.parts.single.accessible, isTrue);
      expect(full.raw, contains('Extras'));
      expect(full.raw, contains('Related'));

      final artist = tracks.first.grandparentRatingKey!;
      expect(
        (await plex.library.item(ratingKey: artist))!.preferences,
        isEmpty,
      );
      final settings = (await plex.library.item(
        ratingKey: artist,
        options: const PlexItemOptions(includePreferences: true),
      ))!.preferences;
      expect(settings.map((s) => s.id), contains('albumSort'));
    });

    test('a bookmark keeps its title', () async {
      Future<List<PlexMarker>> markers() async => (await plex.library.item(
        ratingKey: rich,
        includeMarkers: true,
      ))!.markers;
      await plex.library.createMarker(
        ids: rich,
        type: const PlexMarkerType('bookmark'),
        startTimeOffset: 5000,
        title: 'The chase',
      );
      final made = (await markers()).single;
      expect((made.title, made.start.inSeconds), ('The chase', 5));
      await plex.library.editMarker(
        ids: rich,
        marker: '${made.id}',
        type: const PlexMarkerType('bookmark'),
        startTimeOffset: 6000,
        attributes: {'title': 'The end'},
      );
      final edited = (await markers()).single;
      expect((edited.title, edited.start.inSeconds), ('The end', 6));
      await plex.library.deleteMarker(ids: rich, marker: '${edited.id}');
      expect(await markers(), isEmpty);
    });

    test('PlexTranscodeOptions change what the server decides', () async {
      var n = 0;
      Future<Map<String, Object?>> media(PlexTranscodeOptions options) async {
        final film = await plex.streaming.startVideoTranscode(
          ratingKey: rich,
          session: 'dart-plex-it-options-${n++}',
          options: options,
        );
        expect(
          film.decision.isPlayable,
          isTrue,
          reason: '${film.decision.raw}',
        );
        final item = (film.decision.raw['Metadata']! as List).first as Map;
        return (item['Media'] as List).first as Map<String, Object?>;
      }

      final plain = await media(const PlexTranscodeOptions());
      expect('${plain['audioChannels']}', '6');
      final stereo = await media(const PlexTranscodeOptions(audioChannels: 2));
      expect('${stereo['audioChannels']}', '2');
      final small = await media(
        const PlexTranscodeOptions(videoResolution: '640x360'),
      );
      expect((small['width'], plain['width']), (640, 1280));
      final slow = await media(
        const PlexTranscodeOptions(videoBitrateKbps: 300),
      );
      expect(slow['bitrate']! as int, lessThan(plain['bitrate']! as int));
    });

    test('a session that is not running has no fallback', () async {
      Future<void> fallback(String? session) => plex.transcoder.triggerFallback(
        transcodeType: 'video',
        session: session,
      );
      Matcher status(int code) => throwsA(
        isA<PlexException>().having((e) => e.statusCode, 'status', code),
      );
      await expectLater(fallback('no-such-session'), status(404));
      await expectLater(fallback(null), status(400));
    });

    test('the selected subtitles come as a file of their own', () async {
      final part = (await plex.library.item(
        ratingKey: rich,
      ))!.media.single.parts.single;
      final srt = part.streams.firstWhere((s) => s.codec == 'srt');
      await plex.library.setPartStreamSelection(
        partId: '${part.id}',
        subtitleStreamID: '${srt.id}',
      );
      Future<String> file(String format) async {
        final subtitles = await plex.streaming.startSubtitleTranscode(
          ratingKey: rich,
          session: 'dart-plex-it-subtitles-$format',
          format: format,
        );
        final res = await plex.requestStream(subtitles.url);
        final bytes = await res.stream.expand((b) => b).toList();
        return String.fromCharCodes(bytes);
      }

      final plain = await file('srt');
      expect(plain, allOf(startsWith('1\n'), contains('Hello')));
      final web = await file('webvtt');
      expect(web, allOf(startsWith('WEBVTT'), contains('Hello')));
    }, timeout: const Timeout(Duration(seconds: 90)));

    test('a download keeps to the options', () async {
      final downloads = PlexClient(
        credentials: const PlexCredentials(
          clientIdentifier: 'dart-plex-it-downloads',
          product: 'dart_plex integration tests',
          version: '0.0.1',
          device: 'integration-tests',
          deviceName: 'dart_plex integration tests',
          platform: 'Test',
          clientProfileExtra:
              'add-transcode-target(type=videoProfile&context=static'
              '&protocol=http&container=mp4&videoCodec=h264&audioCodec=aac)',
        ),
      );
      final cache = PlexBootstrapCache.load();
      downloads.connect(cache.baseUrl, accessToken: cache.token);
      final PlexDownloadQueue queue;
      try {
        queue = await downloads.downloadQueue.create();
      } on PlexException catch (e) {
        if (!e.isNotFound) rethrow;
        return markTestSkipped('needs a claimed server');
      }
      await downloads.downloadQueue.add(
        queueId: queue.id,
        keys: ['/library/metadata/$rich'],
        clientProfileName: 'Generic',
        options: const PlexTranscodeOptions(videoResolution: '640x360'),
      );
      final item = (await downloads.downloadQueue.items(
        queueId: queue.id,
      )).last;
      addTearDown(
        () =>
            downloads.downloadQueue.remove(queueId: queue.id, itemId: item.id),
      );
      Map<String, Object?>? decided;
      for (var i = 0; i < 20 && decided == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        decided = await downloads
            .request<Map<String, Object?>>(
              '/downloadQueue/${queue.id}/item/${item.id}/decision',
            )
            .then<Map<String, Object?>?>((r) => r.data)
            .onError<PlexException>((_, _) => null);
        if (!'$decided'.contains('width')) decided = null;
      }
      expect('$decided', contains('width: 640'));
    });

    test('play queues and playlists fill each other', () async {
      final keys = [for (final t in tracks) t.ratingKey];
      final playlist = await plex.playlists.create(
        title: 'it parameters',
        type: PlexMediaType.audio,
        machineIdentifier: machine,
        itemRatingKeys: keys,
      );
      addTearDown(() => plex.playlists.delete(playlistId: playlist.ratingKey));
      final one = await plex.playlists.get(playlistId: playlist.ratingKey);
      expect(one!.title, 'it parameters');
      expect(await plex.playlists.get(playlistId: '99999999'), isNull);

      final queue = await plex.playQueues.create(
        type: PlexMediaType.audio,
        playlistId: playlist.ratingKey,
      );
      expect(queue.items.map((t) => t.ratingKey), keys);
      final id = queue.id;
      final middle = queue.items[1].playQueueItemId;
      Future<List<String>> window({
        bool before = true,
        bool after = true,
      }) async => [
        for (final t in await plex.playQueues.items(
          playQueueId: id,
          center: middle,
          includeBefore: before,
          includeAfter: after,
        ))
          t.ratingKey,
      ];
      expect(await window(before: false), [keys[2]]);
      expect(await window(after: false), [keys[0]]);

      final copy = await plex.playlists.createFromPlayQueue(
        title: 'it copy',
        type: PlexMediaType.audio,
        playQueueId: id,
      );
      addTearDown(() => plex.playlists.delete(playlistId: copy.ratingKey));
      Future<int> length() async =>
          (await plex.playlists.items(playlistId: copy.ratingKey)).length;
      expect(await length(), 3);
      expect(
        await plex.playlists.items(
          playlistId: copy.ratingKey,
          type: PlexMetadataType.movie,
        ),
        isEmpty,
      );
      await plex.playlists.clear(playlistId: copy.ratingKey);
      expect(await length(), 0);
      await plex.playlists.addPlayQueue(
        playlistId: copy.ratingKey,
        playQueueId: id,
      );
      expect(await length(), 3);
    });

    test('a smart playlist follows its search', () async {
      String search(List<PlexFilter> filters, {int? limit}) =>
          PlexPlaylistsApi.searchUri(
            machineIdentifier: machine,
            sectionId: music,
            type: PlexMetadataType.track,
            filters: filters,
            sort: PlexSort.titleSort.desc,
            limit: limit,
          );
      final smart = await plex.playlists.createSmart(
        title: 'it smart',
        type: PlexMediaType.audio,
        uri: search([PlexFilter.titleContains('Track')], limit: 2),
      );
      addTearDown(() => plex.playlists.delete(playlistId: smart.ratingKey));
      Future<List<String>> names() async => [
        for (final t in await plex.playlists.items(playlistId: smart.ratingKey))
          t.title,
      ];
      expect(smart.smart, isTrue);
      expect(await names(), ['Track 3', 'Track 2']);
      await plex.playlists.updateSmart(
        playlistId: smart.ratingKey,
        uri: search([PlexFilter.titleIs('Track 1')]),
      );
      expect(await names(), ['Track 1']);
    });

    test('positions, ratings and history of one item', () async {
      Future<PlexMetadata> film() async =>
          (await plex.library.item(ratingKey: rich))!;
      await plex.playback.setPosition(
        ratingKey: rich,
        position: const Duration(seconds: 70),
      );
      expect((await film()).viewOffset, const Duration(seconds: 70));
      await plex.playback.removeFromContinueWatching(ratingKey: rich);
      final going = await plex.hubs.continueWatching();
      expect(going.map((m) => m.ratingKey), isNot(contains(rich)));

      final at = DateTime.utc(2017, 7, 14);
      await plex.playback.rate(ratingKey: rich, rating: 8, ratedAt: at);
      expect((await film()).lastRatedAt, at);

      for (final (state, seconds) in const [
        (PlexPlayState.playing, 1),
        (PlexPlayState.playing, 88),
        (PlexPlayState.stopped, 89),
      ]) {
        await plex.playback.timeline(
          ratingKey: rich,
          playState: state,
          timeMs: seconds * 1000,
          durationMs: 90000,
        );
      }
      var plays = 0;
      for (var i = 0; i < 20 && plays == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        plays = (await plex.sessions.history(ratingKey: rich)).items.length;
      }
      expect(plays, 1);
      final others = await plex.sessions.history(ratingKey: test_);
      expect(others.items, isEmpty);

      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      Future<int> between(int? from, int? to) async =>
          (await plex.sessions.history(
            ratingKey: rich,
            mindate: from,
            maxdate: to,
          )).items.length;
      expect(await between(now - 3600, now + 3600), 1);
      expect(await between(now + 3600, null), 0);
      expect(await between(null, now - 3600), 0);
    });

    test('a search across the server, scored', () async {
      final found = await plex.search.library(query: 'track');
      expect(found.map((r) => r.item?.title), contains(startsWith('Track')));
      expect(found.first.score, isNotNull);
      final films = await plex.search.library(
        query: 'track',
        types: ['movies'],
      );
      expect(
        films.map((r) => r.item?.type),
        everyElement(PlexMetadataType.movie),
      );
      final one = await plex.search.library(
        query: 'track',
        types: ['music'],
        limit: 1,
      );
      expect(one, hasLength(1));
    });

    test('findMatches finds what it is told', () async {
      final track = await plex.library.findMatches(
        type: PlexMetadataType.track,
        grandparentTitle: 'Test Artist',
        parentTitle: 'Test Album',
        parentIndex: 1,
        index: 2,
      );
      expect(track.map((t) => t.title), ['Track 2']);
      Future<int> films(int year) async => (await plex.library.findMatches(
        type: PlexMetadataType.movie,
        title: 'Test Movie',
        year: year,
      )).length;
      final of2020 = (await plex.library.item(ratingKey: test_))!.year;
      if (of2020 != null) expect(await films(of2020), isPositive);
      expect(await films(1999), 0);
    });

    test('a composite cover has the size asked for', () async {
      Future<int> bytes(PlexCompositeOptions options) async {
        final res = await plex.requestStream(
          plex.library.sectionCompositeImageUrl(
            sectionId: movies,
            updatedAt: 1,
            options: options,
          ),
        );
        return (await res.stream.expand((b) => b).toList()).length;
      }

      final normal = await bytes(const PlexCompositeOptions());
      final small = await bytes(
        const PlexCompositeOptions(width: 64, height: 64),
      );
      expect(small, lessThan(normal));
    });

    test('a picture taken off an item stays off', () async {
      Future<String?> thumb() async =>
          (await plex.library.item(ratingKey: rich))!.thumb;
      expect(await thumb(), isNotNull);
      await plex.library.deleteItemArtwork(ids: rich, element: 'thumb');
      expect(await thumb(), isNull);
    });

    test('who and what has used the server', () async {
      expect(await plex.server.accounts(), isNotEmpty);
      expect(await plex.server.knownDevices(), isNotEmpty);
      final agents = await plex.server.agents();
      final music = await plex.server.agents(type: PlexMetadataType.artist);
      expect(music.map((a) => a.identifier), contains('tv.plex.agents.music'));
      expect(music.length, lessThan(agents.length));
    });

    test('browse lists folders, and files when asked', () async {
      final roots = await plex.server.browse();
      expect(roots.map((p) => p.path), contains('/data'));
      final films = await plex.server.browse(path: '/data/Movies');
      expect(films, hasLength(2));
      final rich = films.firstWhere((p) => p.title.startsWith('Rich')).path;
      expect(await plex.server.browse(path: rich), isEmpty);
      final files = await plex.server.browse(path: rich, includeFiles: true);
      expect(files.single.isFile, isTrue);
      expect(files.single.path, '$rich/Rich Movie (2010).mkv');
    });

    test('the timeline of a section', () async {
      final timeline = await plex.library.sectionTimeline(sectionId: movies);
      expect(
        timeline.items.map((m) => m.ratingKey),
        containsAll([rich, test_]),
      );
      expect(timeline.latestEntryAt, isNotNull);
    });

    test('settings change together or not at all', () async {
      if (!hasSettings) return markTestSkipped('PMS 1.43.6 and later');
      final general = await plex.preferences.settings(groups: ['general']);
      expect(general.map((s) => s.group).toSet(), {'general'});
      final screen = await plex.preferences.settingsScreen();
      expect(screen.groups, containsPair('general', 'General'));
      expect(screen.categories, isNotEmpty);
      expect(await plex.preferences.setting(id: 'NoSuchSetting'), isNull);

      Future<Object?> value() async {
        final s = (await plex.preferences.setting(id: 'ButlerSchedule'))!;
        return s.value ?? s.defaultValue;
      }

      final before = await value();
      addTearDown(() async {
        await plex.preferences.updateSettings({'ButlerSchedule': before});
      });
      await plex.preferences.updateSettings({
        'ButlerSchedule': {'start': 3600, 'end': 14400},
      });
      expect(await value(), {'start': 3600, 'end': 14400});
      await expectLater(
        plex.preferences.updateSettings({
          'ButlerSchedule': {'start': 10800, 'end': 21600},
          'NoSuchSetting': 1,
        }),
        throwsA(
          isA<PlexException>()
              .having((e) => e.statusCode, 'status', 400)
              .having((e) => '${e.body}', 'body', contains('unknownSetting')),
        ),
      );
      expect(await value(), {'start': 3600, 'end': 14400});
    });

    test('groups of metadata providers', () async {
      final List<PlexMetadataProvider> all;
      try {
        all = await plex.providers.metadataProviders();
      } on PlexException catch (e) {
        if (!e.isNotFound) rethrow;
        return markTestSkipped('PMS 1.43.6 and later');
      }
      final forMusic = await plex.providers.metadataProviders(
        types: [PlexMetadataType.artist],
      );
      expect(forMusic.length, lessThan(all.length));
      expect(
        forMusic.expand((p) => p.metadataTypes),
        contains(PlexMetadataType.artist.value),
      );
      final first = forMusic.first;
      expect(
        (await plex.providers.metadataProvider(id: first.id))!.identifier,
        first.identifier,
      );

      final made = (await plex.providers.createMetadataGroup(
        title: 'it group',
        primaryIdentifier: first.identifier,
      )).firstWhere((g) => g.title == 'it group');
      addTearDown(() async {
        if (await plex.providers.metadataGroup(groupId: made.id) != null) {
          await plex.providers.deleteMetadataGroup(groupId: made.id);
        }
      });
      await plex.providers.renameMetadataGroup(
        groupId: made.id,
        title: 'it renamed',
      );
      Future<List<int?>> members() async => [
        for (final i in (await plex.providers.metadataGroup(
          groupId: made.id,
        ))!.items)
          i.providerId,
      ];
      final before = await members();
      final other = forMusic.firstWhere((p) => p.agentType != 'primary').id;
      await plex.providers.setMetadataGroupItem(
        groupId: made.id,
        providerId: other,
      );
      expect(await members(), contains(other));
      await plex.providers.removeMetadataGroupItem(
        groupId: made.id,
        providerId: other,
      );
      expect(await members(), before);
      final groups = await plex.providers.metadataGroups();
      expect(groups.map((g) => g.title), contains('it renamed'));
      await plex.providers.deleteMetadataGroup(groupId: made.id);
      expect(await plex.providers.metadataGroup(groupId: made.id), isNull);
    });
  }, skip: bootstrapSkipReason);
}
