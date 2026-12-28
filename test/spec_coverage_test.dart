// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Every operation, query parameter and body of the pinned OpenAPI documents
/// can be sent through a typed method, or is listed in [_leftOut] with the
/// reason it cannot.
///
/// The other direction, that nothing else is sent, is
/// `spec_contract_test.dart`.
@TestOn('vm')
library;

import 'package:test/test.dart';

import '_helpers/spec_calls.dart';
import '_helpers/spec_gaps.dart';

/// What no typed method sends, with why. A key is `METHOD /route` for an
/// operation and `METHOD /route ? name` for a query parameter; `*` matches
/// anything.
///
/// "404" and "ignored" were seen on PMS 1.43.6 and 1.43.2. A 200 alone proves
/// nothing: PMS gives an empty container to any path at the root.
const _leftOut = <String, String>{
  // -- What the server does not have ----------------------------------------
  'POST /library/sections/{sectionId}/emptyTrash': _missing,
  'GET /library/sections/{sectionId}/emptyTrash': _missing,
  'POST /library/sections/{sectionId}/optimize': _missing,
  'GET /library/sections/{sectionId}/optimize': _missing,
  'GET /library/optimize': _missing,
  'POST /library/optimize': _missing,
  'POST /library/sections/all': _missing,
  '* /library/sections/{sectionId}/edit': _missing,
  'PUT /library/sections/{sectionId}/move': _missing,
  'GET /library/sections/{sectionId}/agents': _missing,
  'GET /library/sections/{sectionId}/artists': _missing,
  'GET /library/sections/{sectionId}/by*': _missing,
  'GET /library/sections/{sectionId}/clips': _missing,
  'GET /library/sections/{sectionId}/episodes': _missing,
  'GET /library/sections/{sectionId}/firstCharacters':
      '404: the route is /firstCharacter, which firstCharacters() calls',
  'GET /library/sections/{sectionId}/hubs': _missing,
  'GET /library/sections/{sectionId}/match': _missing,
  'GET /library/sections/{sectionId}/movies': _missing,
  'GET /library/sections/{sectionId}/photos': _missing,
  'GET /library/sections/{sectionId}/playlists': _missing,
  'GET /library/sections/{sectionId}/settings': _missing,
  'GET /library/sections/{sectionId}/shows': _missing,
  'GET /library/sections/{sectionId}/tags': _missing,
  'GET /library/sections/{sectionId}/unmatch': _missing,
  'GET /library/sections/watchlist/all': _missing,
  '* /actions/*Watchlist': _missing,
  'GET /library/metadata/{id}/computePath':
      '404: the route is of a section, which computePath() calls',
  'GET /library/metadata/{id}/grandparent': _missing,
  'GET /library/metadata/{id}/onDeck': _missing,
  'GET /library/metadata/{id}/parent': _missing,
  'GET /library/metadata/{id}/reviews': _missing,
  'PUT /library/collections/{collectionId}/items/{itemId}':
      '404, and the item stays: DELETE removes it',
  'GET /media/grabbers/devices/discover': '404: the server takes a POST',
  'PATCH /livetv/dvrs/{dvrId}': _noDvr,
  'PUT /livetv/dvrs/{dvrId}': _noDvr,
  'GET /livetv/dvrs/{dvrId}/channels': _noDvr,
  'GET /livetv/dvrs/{dvrId}/guide': _noDvr,
  'GET /livetv/dvrs/{dvrId}/recordings': _noDvr,
  'GET /livetv/epg/guide': _missing,
  'GET /livetv/epg/search': _missing,
  'GET /livetv/recordings': _missing,
  'DELETE /livetv/sessions/{sessionId}': _missing,
  'GET /music/:/transcode': _missing,
  'GET /server/access_tokens': _missing,
  'GET /statistics/*': _missing,
  'GET /system/agents/{agentId}': _missing,
  'GET /system/settings': _missing,
  'GET /system/updates': _missing,
  '* /sync/*': _missing,
  'GET /cloud_server': _nothing,
  'GET /diagnostics': _nothing,
  'GET /ping': _nothing,
  'GET /resources': _nothing,
  'GET /server': _nothing,
  'GET /sync': _nothing,
  'DELETE /playlists': _nothing,

  // -- plex.tv, not the server ----------------------------------------------
  // `plex.account` has what an app needs of it, at the addresses in use now.
  '* /api/*': _plexTv,
  '* /auth/*': _plexTv,
  '* /pins*': _plexTv,
  '* /user/*': _plexTv,
  '* /users/*': _plexTv,
  '* /home/users*': _plexTv,
  '* /sharings/*': _plexTv,
  '* /webhooks': _plexTv,
  '* /shared_servers': _plexTv,
  '* /servers/{machineId}*': _plexTv,
  'GET /claim/token.json': _plexTv,
  'GET /downloads/{channel}.json': _plexTv,
  'GET /features': _plexTv,
  'GET /friends': _plexTv,
  'GET /geoip': _plexTv,
  'GET /home': _plexTv,
  'GET /ip': _plexTv,
  'GET /server/users/features': _plexTv,
  'GET /user': _plexTv,
  'GET /users': _plexTv,

  // -- Remote control of another player -------------------------------------
  // The server passes on whatever follows /player/, so the names belong to the
  // players. `plex.players` has a method for each one that they document.
  'POST /player/playback/audioStream': _setStreams,
  'POST /player/playback/subtitleStream': _setStreams,
  'POST /player/playback/videoStream': _setStreams,
  'POST /player/playback/setTextStream': _setStreams,
  'POST /player/playback/volume': _setParameters,
  'POST /player/playback/mute': _setParameters,
  'POST /player/playback/unmute': _setParameters,
  'POST /player/playback/seek': 'players.seekTo()',
  'POST /player/playback/setViewOffset': 'players.seekTo()',
  'POST /player/playback/setState': 'players.play(), pause() and stop()',
  'POST /player/playback/skipBy': 'players.skipNext() and skipPrevious()',
  'POST /player/playback/setRating': 'playback.rate() gives the rating',

  // -- Twice: another method does the same ----------------------------------
  'POST /:/timeline': 'timeline() sends it as a GET, which counts plays too',
  'POST /status/sessions/terminate': 'terminate() sends it as a GET',
  'GET /library/sections/{sectionId}/refresh': 'the same as the POST',
  'GET /library/sections/{sectionId}/newest':
      'allByType() sorted by PlexSort.addedAt',
  'GET /library/sections/{sectionId}/unwatched':
      'allByType() with PlexFilter.unplayed()',
  'GET /library/sections/{sectionId}/label':
      'filterValues() reads this and every other list of filter values',
  'POST /library/metadata/{id}/arts': _artwork,
  'POST /library/metadata/{id}/posters': _artwork,
  'GET /hubs/continueWatching/items': 'drill() follows the key of the hub',
  'GET /hubs/home/recentlyAdded': 'drill() follows the key of the hub',
  'GET /hubs/items ? count': 'the same as the page size',
  'GET /library': 'an index of three routes that have methods of their own',
  'GET /servers': 'only the server itself: identity() says as much',
  'DELETE /library/sections/{sectionId}/collection/{collectionId}':
      '404 for a collection that is there: collections.delete() removes it',
  'DELETE /status/sessions/history/{historyId}':
      'deleteHistoryEntry() follows the key of the entry',
  'GET /library/sections/{sectionId}/all ? addedAt*': _filter,
  'GET /library/sections/{sectionId}/all ? updatedAt*': _filter,
  'GET /library/sections/{sectionId}/all ? contentRating': _filter,
  'GET /library/sections/{sectionId}/all ? firstCharacter':
      'ignored: PlexFilter.firstCharacter goes in the path',
  'GET /library/sections/{sectionId}/all ? resolution': _filter,
  'GET /library/sections/{sectionId}/all ? studio': _filter,
  'GET /library/sections/{sectionId}/all ? year': _filter,
  'GET /library/sections/{sectionId}/all ? includeMeta':
      'filters() and sectionSorts() read the same',
  'GET /library/sections/{sectionId}/folder ? includeMeta':
      'filters() and sectionSorts() read the same',
  'GET /status/sessions/history/all ? viewedAt':
      'mindate and maxdate with the same value',

  // -- A map of the caller's carries them -----------------------------------
  'PUT /library/sections/{sectionId}/all ? album.title.*': _changes,
  'PUT /library/sections/{sectionId}/all ? artist.title.*': _changes,
  'PUT /library/sections/{sectionId}/all ? field.*': _changes,
  'PUT /library/sections/{sectionId}/all ? title.value': _changes,
  'PUT /library/sections/{sectionId}/all ? tagtype*': _changes,
  'PUT /livetv/dvrs/{dvrId}/prefs ? value': 'a key of the prefs map',
  'PUT /media/grabbers/devices/{deviceId}/prefs ? value':
      'a key of the prefs map',

  // -- Not an HTTP call -----------------------------------------------------
  'GET /:/eventsource/notifications': 'connectEventSource() opens it',
  'GET /:/websocket*/notifications': 'connectWebSocket() opens one',

  // -- The server writes these ----------------------------------------------
  'GET /{transcodeType}/:/transcode/universal/session/*':
      'addresses inside the playlist that start answers',

  // -- What the server ignores: the answer was the same with and without ----
  'GET /library/sections/{sectionId}/all ? async*': _ignored,
  'GET /library/sections/{sectionId}/all ? checkFiles': _ignored,
  'GET /library/sections/{sectionId}/all ? nocache': _ignored,
  'GET /library/sections/{sectionId}/all ? skipRefresh': _ignored,
  'GET /library/sections/{sectionId}/all ? includeA*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeBanner': _ignored,
  'GET /library/sections/{sectionId}/all ? includeCh*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeCon*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeCr*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeE*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeFields': _ignored,
  'GET /library/sections/{sectionId}/all ? includeLoudnessRamps': _ignored,
  'GET /library/sections/{sectionId}/all ? includeO*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeP*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeR*': _ignored,
  'GET /library/sections/{sectionId}/all ? includeStations': _ignored,
  'GET /library/sections/{sectionId}/all ? includeTh*': _ignored,
  'GET /library/sections/{sectionId}/all ? filters': _ignored,
  'PUT /library/sections/{sectionId}/all ? filters':
      'ignored, and then the whole section changes: each filter is a '
      'parameter of its own',
  'PUT /library/sections/{sectionId} ? locations':
      'ignored: the server reads `location`',
  'GET /library/sections/{sectionId}/common ? mediaQuery': _ignored,
  'GET /library/sections/{sectionId}/composite/{updatedAt} ? mediaQuery':
      _ignored,
  'GET /library/metadata/{id}/children ? includeMeta': _ignored,
  'GET /library/metadata/{ids} ? includeGuids': 'the ids are always there',
  'GET /hubs/search/voice ? includeCollections': _ignored,
  'GET /library/search ? includeMetadata': _ignored,
  'GET /library/search ? searchProviders': _ignored,
  'GET /status/sessions/history/all ? deviceID': _ignored,
  'GET /status/sessions/history/all ? include*': _ignored,
  'PUT /library/metadata/{ids}/refresh ? skipRefresh': _ignored,
  'PUT /:/scrobble ? uri': '404 with it and no key',
  'PUT /:/unscrobble ? uri': '404 with it and no key',
  'PUT /actions/removeFromContinueWatching ? key':
      'the server reads `ratingKey`',
  '* /{transcodeType}/:/transcode/universal/* ? transcodeSessionId':
      'ignored, or 400: the server reads `session`',
  'GET /{transcodeType}/:/transcode/universal/* ? copyts': _ignored,
  'GET /{transcodeType}/:/transcode/universal/subtitles ? maxVideoBitrate':
      'the answer has no picture',
  'GET /{transcodeType}/:/transcode/universal/* ? platform':
      'ignored: the X-Plex-Platform of the credentials says it',
  'POST /downloadQueue/{queueId}/add ? path': 'ignored: `keys` says it',
  'POST /downloadQueue/{queueId}/add ? offset': _ignored,
  'POST /downloadQueue/{queueId}/add ? protocol':
      'a download is a file: with hls the item fails',
};

const _missing = 'the server answers 404';
const _noDvr =
    'the server answers 404, and the official document has no such route. It was '
    'tried without a DVR, so this one is less sure than the others';
const _nothing = 'the empty container of a path that is not a route';
const _plexTv = 'a route of plex.tv, not of the server';
const _setStreams = 'players.setStreams()';
const _setParameters = 'players.setParameters()';
const _artwork = 'the POST of /{element}, which has a method';
const _filter = 'a PlexFilter';
const _changes = 'PlexItemChanges writes it into `changes`';
const _ignored = 'the server ignores it';

void main() {
  test('everything in the pinned specs can be sent, or says why not', () async {
    final sent = sentTo(await callEverySubApi());
    final gaps = <String>{};
    final covered = <String>{};
    for (final official in const [true, false]) {
      final operations = loadSpecOperations(official: official);
      final found = specGaps(
        operations,
        sent,
        freeFormKey: freeFormKey,
        // No body of these documents is JSON with fields of its own.
        resolve: (_) => const {},
      );
      final parameters = operations.values.expand((o) => o.parameters).length;
      final open = explainGaps(
        found.missing,
        _leftOut,
        sent: const {},
      ).open.length;
      // ignore: avoid_print
      print(
        'spec coverage, ${official ? 'official' : 'only in the community one'}: '
        '${operations.length} operations and $parameters query parameters; '
        '${found.missing.length} gaps, $open without a reason',
      );
      expect(operations.length, greaterThan(official ? 270 : 100));
      gaps.addAll(found.missing);
      covered.addAll(found.sent);
    }
    final (:open, :stale, :tooWide) = explainGaps(
      gaps,
      _leftOut,
      sent: covered,
    );
    expect(open, isEmpty, reason: 'never sent:\n${open.join('\n')}');
    expect(stale, isEmpty, reason: 'sent now, or no longer in the spec');
    expect(tooWide, isEmpty, reason: tooWide.join('\n'));
  });
}
