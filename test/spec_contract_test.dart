// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Contract test against the pinned OpenAPI documents: Plex's own
/// (`docs/plex-official-openapi.json`) and the community's
/// (`docs/plex-api-spec.yaml`), which adds the routes the first leaves out.
///
/// Every public method of every sub-API is called through `dart:mirrors`
/// with stand-in arguments, every optional parameter filled, so every query
/// parameter the wrapper can send is sent. Each request that leaves the
/// client is checked:
///
/// * its path matches a documented route,
/// * that route documents its HTTP method,
/// * every query parameter is one the route declares, spelt with the
///   same case (PMS reads `excludeParentID`, not `excludeParentId`).
///
/// A map parameter that nests (`prefs[key]=…`) is checked by its outer
/// name.
///
/// PMS ignores a query parameter it does not know and answers 200 with
/// a *wider* result, so a misspelt or misplaced parameter is invisible
/// everywhere else. The documents leave out some parameters PMS does read;
/// each of those is listed in [_allowedExtras] with how it was verified.
///
/// The other direction, that everything the documents have can be sent, is
/// `spec_coverage_test.dart`.
@TestOn('vm')
library;

import 'package:test/test.dart';

import '_helpers/spec_calls.dart';

/// The server passes the parameters on, whatever they are.
const _relayed = 'reached a player of our own; verified on PMS 1.43.2';
const _command = {
  'X-Plex-Target-Client-Identifier': _relayed,
  'commandID': _relayed,
  'type': _relayed,
};

/// Query parameters a route does not declare, with why they are sent.
/// Keys are `METHOD /spec/route`, values parameter name → reason.
const _allowedExtras = <String, Map<String, String>>{
  '*': {
    // The document lists these as headers; PMS reads every X-Plex-* header
    // as a query parameter too (its own API Info section says so), and
    // URLs a player opens must carry the token in the query.
    'X-Plex-Token': 'auth for URLs opened by a player',
    'X-Plex-Container-Start': 'paging, header or query (API Info)',
    'X-Plex-Container-Size': 'paging, header or query (API Info)',
    'X-Plex-Client-Identifier': 'X-Plex-* header as query (API Info)',
    'X-Plex-Product': 'X-Plex-* header as query (API Info)',
    'X-Plex-Version': 'X-Plex-* header as query (API Info)',
    'X-Plex-Platform': 'X-Plex-* header as query (API Info)',
    'X-Plex-Device': 'X-Plex-* header as query (API Info)',
    'X-Plex-Device-Name': 'X-Plex-* header as query (API Info)',
    'X-Plex-Client-Profile-Name':
        'picks the base profile; without one Linux/macOS get 400 (verified)',
    'X-Plex-Client-Profile-Extra':
        'transcode target and bitrate limitation (verified: 96 -> 96 kbps)',
  },
  'POST /playlists/upload': {
    'sectionID':
        'PMS 1.43.6 answers 400 without it ("Missing required query '
        'parameter sectionID"), and imports with it',
  },
  'GET /library/sections/{sectionId}/all': {
    'type':
        'the item kind; verified on PMS 1.43.2 (integration: library, music)',
    'sort':
        'section sort syntax; verified on PMS 1.43.2 (integration: library)',
    // PlexFilter conditions travel as their own parameters (genre=6,
    // year>>=2009): plex_library_filter_test pins the encoding and the
    // integration suite their effect.
    ..._filterFields,
  },
  'GET /library/metadata/{id}/children': {
    'sort': 'index:desc reversed an album; verified on PMS 1.43.2',
    ..._excludeParams,
  },
  'GET /library/metadata/{ids}/allLeaves': _excludeParams,
  'GET /library/metadata/{id}/grandchildren': _excludeParams,
  'GET /library/sections/{sectionId}/albums': _excludeParams,
  'GET /playlists/{playlistId}/items': _excludeParams,
  'PUT /library/metadata/{ids}': {
    'type': 'edit with type=9 changed an album title; verified on PMS 1.43.2',
  },
  // The official document says `mediaQuery` for the section filter syntax.
  'GET /library/sections/{sectionId}/autocomplete': _filterFields,
  'GET /library/sections/{sectionId}/firstCharacter': _filterFields,
  'GET /library/sections/{sectionId}/collections': _filterFields,
  'GET /library/sections/{sectionId}/audioCodec': _facetFields,
  'GET /library/sections/{sectionId}/audioLanguage': _facetFields,
  'GET /library/sections/{sectionId}/audioLayout': _facetFields,
  'GET /library/sections/{sectionId}/subtitleCodec': _facetFields,
  'GET /library/sections/{sectionId}/subtitleLanguage': _facetFields,
  'GET /library/sections/{sectionId}/videoCodec': _facetFields,
  'GET /library/all': {
    'sort': 'as in a section; verified on PMS 1.43.6',
    ..._facetFields,
  },
  'PUT /library/sections/{sectionId}/all': {
    'id': 'changed the items listed and no other; verified on PMS 1.43.6',
    // `filters`, which the documents have, is ignored: the whole section
    // changes. The same fields as in the GET do narrow.
    ..._filterFields,
  },
  // The documents nest these under `composite`, which PMS ignores.
  'GET /library/sections/{sectionId}/composite/{updatedAt}': _composite,
  'GET /library/collections/{collectionId}/composite/{updatedAt}': _composite,
  'GET /library/metadata/{ids}': {
    'includeBandwidths':
        'added requiredBandwidths to the part; verified on PMS 1.43.2',
    'includeLoudnessRamps': 'adds startRamp and endRamp; PMS 1.43.2',
    'includePreferences': 'adds Preferences; verified on PMS 1.43.6',
  },
  'PUT /actions/removeFromContinueWatching': {
    'ratingKey': '200 with it; verified on PMS 1.43.6',
  },
  'GET /:/progress': {
    'identifier': 'set viewOffset together with key; verified on PMS 1.43.6',
    'state': 'as above',
  },
  'GET /system/agents': {
    'mediaType': 'mediaType=8 kept the music agents; verified on PMS 1.43.6',
  },
  'GET /services/browse/{base64path}': {
    'includeFiles': 'required: 400 without it; verified on PMS 1.43.6',
  },
  'GET /{transcodeType}/:/transcode/universal/subtitles': {
    'session': 'verified on PMS 1.43.6',
  },
  'POST /{transcodeType}/:/transcode/universal/fallback': {
    'session':
        '404 or 412 with it, 400 with the transcodeSessionId of the '
        'documents; verified on PMS 1.43.6',
  },
  'PUT /library/sections/{sectionId}': {
    'location':
        'changed the folders, and the locations of the document did not; '
        'verified on PMS 1.43.6',
  },
  'GET /playlists': {
    'sort': 'titleSort:desc reversed the list; verified on PMS 1.43.2',
    // General filter syntax: title= and userRating>>= narrowed (verified
    // on PMS 1.43.2); the other fields are the section filter syntax.
    ..._filterFields,
  },
  'POST /playlists': {
    'title':
        'creates the named playlist; verified on PMS 1.43.2 (integration: playlists)',
    'type': 'audio playlists; verified on PMS 1.43.2 (integration: playlists)',
    'smart':
        'smart=0 for a regular playlist; verified on PMS 1.43.2 (integration)',
  },
  'PUT /playlists/{playlistId}': {'title': 'renames; verified on PMS 1.43.2'},
  'GET /playQueues/{playQueueId}': {
    'includeChapters':
        'NOT verified: no chapters in a music queue; sent as 0.1 did',
  },
  'POST /playQueues': {
    'includeChapters':
        'NOT verified: no chapters in a music queue; sent as 0.1 did',
    'playQueueItemID': 'NOT verified: sent as 0.1 did',
  },
  'GET /library/sections/{sectionId}/search': {
    'query': 'query=Track answered the tracks; verified on PMS 1.43.2',
    'type': 'required: 400 without it; verified on PMS 1.43.2',
    'limit': 'limit=1 answered one; verified on PMS 1.43.2',
  },
  'GET /player/resources': {..._command},
  'GET /player/timeline/poll': {..._command, 'wait': _relayed},
  'POST /player/playback/playMedia': {
    ..._command,
    'address': _relayed,
    'port': _relayed,
    'protocol': _relayed,
    'containerKey': _relayed,
    'token': _relayed,
  },
  'POST /player/playback/play': {..._command},
  'POST /player/playback/pause': {..._command},
  'POST /player/playback/stop': {..._command},
  'POST /player/playback/skipTo': {..._command},
  'POST /player/playback/stepForward': {..._command},
  'POST /player/playback/stepBack': {..._command},
  'POST /player/playback/setParameters': {..._command},
  'POST /player/playback/setStreams': {..._command},
  'POST /player/playback/refreshPlayQueue': {
    ..._command,
    'playQueueID': _relayed,
  },
  'GET /hubs': {
    'includeMeta':
        'no effect observed on 1.43.2 (identical bodies with, '
        'without and with garbage); sent as 0.1 did',
  },
  'GET /hubs/sections/{sectionId}': {
    'includeMeta': 'no effect observed on 1.43.2; sent as 0.1 did',
  },
  'GET /{transcodeType}/:/transcode/universal/start.{extension}': {
    'audioCodec': 'NOT verified for video (the music path uses a profile)',
    'videoCodec': 'NOT verified: video transcode',
    'container': 'NOT verified: video transcode',
    'fastSeek': 'sent by the verified music start too',
    'maxAudioBitrate': 'NOT verified for video; no effect on music',
    'session': 'session id for ping/stop; verified on PMS 1.43.2',
  },
  'GET /{transcodeType}/:/transcode/universal/decision': {
    'fastSeek': 'verified on PMS 1.43.2 (startAudioTranscode)',
    'session': 'verified on PMS 1.43.2 (startAudioTranscode)',
  },
};

/// The `PlexFilter` fields the stand-in filters send: the
/// section filter syntax, each narrowed a section on PMS 1.43.2
/// (integration: filtering, and the 0.2 review's A/B checks).
const _filterFields = <String, String>{
  'genre': 'genre=5 narrowed, genre=999 emptied; verified on PMS 1.43.2',
  'year>>': 'year>>=2019 kept the 2020 album, 2021 dropped it; verified',
  'title=': 'exact title match; verified on PMS 1.43.2',
  'userRating>>': 'rated() narrowed; verified on PMS 1.43.2',
  'unwatched': 'played()/unplayed() partition a section; verified',
};

/// The same, with the kind of item.
const _facetFields = <String, String>{
  'type': 'narrows to one kind of item; verified on PMS 1.43.6',
  ..._filterFields,
};

/// `PlexCompositeOptions`: each changed the picture on PMS 1.43.6.
const _composite = <String, String>{
  'width': 'verified',
  'height': 'verified',
  'rows': 'verified',
  'cols': 'verified',
  'border': 'verified',
  'format': 'verified',
  'crop': 'verified',
  'repeat': 'verified',
  'media': 'verified',
};

/// `excludeElements` and `excludeFields` on the list routes the document
/// leaves them off (it lists them on `/all` and the history).
const _excludeParams = <String, String>{
  'excludeElements':
      'excludeElements=Media dropped Media from tracks; verified on PMS '
      '1.43.2 (integration: music, playlists)',
  'excludeFields':
      'excludeFields=summary,thumb dropped both; verified on PMS 1.43.2',
};

void main() {
  final routes = loadSpecRoutes();

  test('every request a sub-API sends is in the pinned spec', () async {
    final calls = await callEverySubApi();
    final violations = <String>{};
    for (final SpecCall(:name, :method, :uri) in calls.sent) {
      final route = matchRoute(routes, uri.path, method);
      if (route == null) {
        violations.add('$name: ${uri.path} is not a route in the spec');
        continue;
      }
      final declared = route.paramsByMethod[method];
      if (declared == null) {
        violations.add(
          '$name: $method ${route.path} — the spec has '
          '${route.paramsByMethod.keys.join('/')}',
        );
        continue;
      }
      final allowed = {
        ...?_allowedExtras['*']?.keys,
        ...?_allowedExtras['$method ${route.path}']?.keys,
      };
      for (final q in uri.queryParametersAll.keys) {
        if (q == freeFormKey) continue; // a free-form map
        final k = outerName(q);
        if (!declared.contains(k) && !allowed.contains(k)) {
          violations.add(
            '$name: $method ${route.path} sends "$q", '
            'which the route does not declare',
          );
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
    expect(calls.uncalled, isEmpty, reason: 'every method must be exercised');
    expect(
      skippedMethods.keys.toSet().difference(calls.skippedSeen),
      isEmpty,
      reason: 'skippedMethods names methods that no longer exist',
    );
    expect(calls.sent.length, greaterThan(700));
  });
}
