# Migrating to 0.4.0

0.4.0 has three changes that can break code written for 0.3.3: the
`raw` map is off by default, the members deprecated in 0.3 are
gone, and concurrent identical GETs share one request.

## The `raw` map

Every model's `raw` is now `Map<String, Object?>?`, and it is `null`
unless you turn it on. A page of `PlexMetadata` kept the whole decoded body
beside its typed fields; 50 held pages of 1000 tracks now take about a seventh
of the memory.

Code that reads `raw` stops compiling. If it reads a field the models
type, use the typed field. Otherwise turn the map on, once, before the
requests whose models need it:

```dart
PlexClient.keepRaw = true;
```

| 0.3.3 | 0.4.0 |
| --- | --- |
| `item.raw['Field']` | `item.raw?['Field']`, with `PlexClient.keepRaw = true` |
| `expect(model.raw, …)` in a test | set `PlexClient.keepRaw = true` in `setUpAll` |
| `PlexMetadata(…, raw: {})` built in code | `raw` is optional: leave it out |

`keepRaw` holds for every client on the isolate, and the connection
carries it to the background isolate a large answer is parsed on. A
model you build with `fromJson()` follows it too. Events keep their
`raw` frame either way, and so does `PlexTranscodeDecision`, whose map the library sends
back.

## Removed

| 0.3.x | 0.4.0 |
| --- | --- |
| `plex.account.friends()` and `PlexFriend` | Nothing: plex.tv answers the route with `410 Gone`. `plex.account.connectedUsers()` lists the users the account shares with. |
| `plex.streaming.universalVideoUrl(…)` | `await plex.streaming.startVideoTranscode(…)`, which makes the decision PMS needs before the start |
| `plex.transcoder.startUrl(…)` | `plex.streaming.startVideoTranscode(…)` or `startAudioTranscode(…)` |

## Concurrent GETs

A GET sent while the same GET is in flight, with the same URL, headers
and token, no longer goes out again: it waits for the first one's
answer, and each caller gets its own copy. Cancelling one caller leaves
the others waiting. A write sends what follows it alone, so a read after
a write never gets an answer from before it.

Nothing changes for an app, apart from fewer requests. A test that
counts requests to a fake server, or a fake that answers the same GET
differently each time, can see one request where it saw two. A GET
you send with `request()` that changes state on the server should pass
`coalesce: false`: it then goes alone and, like a write, keeps the GETs
asked for after it from joining one from before it. Turn joining off
for the whole client, or for one call:

```dart
final plex = PlexClient(credentials: credentials, coalesceGets: false);
await plex.request<Map<String, Object?>>('/path', coalesce: false);
```

# Migrating to 0.3.1

0.3.1 changes no signature. Three members are deprecated, two enum
values swap their numbers, and the token stops following a request to
another host. Most apps need nothing.

## Deprecated

They keep working until 0.4.0.

| Deprecated | Use |
| --- | --- |
| `account.friends()` | Nothing replaces it: plex.tv removed the route (`410 Gone`). `account.connectedUsers()` lists the users the account shares with. |
| `streaming.universalVideoUrl(…)` | `await streaming.startVideoTranscode(…)`, which makes the decision PMS needs before the start. |
| `transcoder.startUrl(…)` | `streaming.startVideoTranscode(…)` or `startAudioTranscode(…)`. |

## Photo and photo album

`PlexMetadataType.photo.value` is `13` and `photoAlbum.value` is `14`:
0.3.0 had them the other way round. Code that uses the enum values needs
nothing; code that stored the number, or passes it by hand, does:

| 0.3.0 | 0.3.1 |
| --- | --- |
| `PlexMetadataType.fromValue(13)` is `photoAlbum` | it is `photo` |
| `allByType(type: PlexMetadataType.photo)` asked for albums | it asks for photos |

## The token and other hosts

The token goes to the connected server (its host and port) and to
plex.tv, and nowhere else. `request()`, `requestBytes()`,
`requestStream()` and `downloadToFile()` with a full URL to another host
(artwork on a CDN, say) no longer carry it. To send one there, name it:

```dart
await plex.requestStream(
  'https://other.example/file',
  extraHeaders: {'X-Plex-Token': token},
);
```

A server reached through a second address (its relay while the client is
connected to its local one) is another host too: `connectTo()` that
address, or name the token.

## Behaviour changes

- A URL builder (`library.streamUrl()`, `images.transcodeUrl()`,
  `collections.compositeImageUrl()`, …) throws a `state` `PlexException`
  before `connect()`; it used to answer a string starting with `null`.
  With no token it leaves `X-Plex-Token` out instead of sending it empty.
- An id that is empty, `.` or `..` throws an `ArgumentError` before
  anything is sent; a call that returns a `Future` reports it through the
  `Future`.
- `connect()` throws a `state` error for a URL without `http://` or
  `https://`.
- `server.ping()` rethrows a cancellation and a `state` error; it still
  answers `false` when the server does not.
- `connectEventSource()` ends with a `timeout` error after 60 silent
  seconds (PMS pings every 10); pass `idleTimeout: null` to wait forever.
  Its frames now have their real `type`, where 0.3.0 gave `unknown`.
- `PlexClient.close()` closes the notification streams as well.
- `PlexHomeUser.protected` no longer counts an account password as a PIN.

# Migrating to 0.3.0

0.3.0 needs Dart 3.10, types the answers that were still maps, types the
sort and type parameters, and removes what 0.2 deprecated. Sign-in with a
plex.tv JWT is new and optional: a legacy token keeps working.

## Dart 3.10

The package needs Dart `3.10` or later. Flutter 3.38 ships Dart 3.10.

## Fakes of the client

`PlexClient` and the sub-APIs gained members. A fake that implements one
must add them, or extend a mocking library's mock instead.

## Removed

| 0.2.x | 0.3.0 |
| --- | --- |
| `PlexDVRsApi` | `PlexDvrsApi` |
| `e.isRetriable`, `type.isRetriable` | `e.isNetworkFailure`, or `e.isTransient` to include 5xx and 429 |
| `timeline(state: 'playing', …)`, `PlexPlaybackApi.statePlaying` | `timeline(playState: PlexPlayState.playing, …)` |
| `timeline(playQueueItemId: '7', …)` | `timeline(playQueueItemID: 7, …)` |
| `streaming.universalAudioUrl(…)` | `await streaming.startAudioTranscode(…)` |
| `nearestToTrack(excludeParentID: 2)` | `nearestToTrack(excludeParentRatingKey: '2')` |

## Sort and type parameters

Strings that the server reads as a fixed vocabulary are typed. A value
the package does not list is still one constructor away, since
`PlexSort`, `PlexMediaType` and `PlexMarkerType` are extension types over
the wire string.

| 0.2.x | 0.3.0 |
| --- | --- |
| `sort: 'titleSort:asc'` | `sort: PlexSort.titleSort.asc` |
| `sort: 'addedAt:desc'` | `sort: PlexSort.addedAt.desc` |
| `sort: 'viewedAt:desc'` | `sort: const PlexSort('viewedAt').desc` |
| `playlists.list(type: 'audio')`, `create(type: 'audio')`, `playQueues.create(type: 'audio')` | `type: PlexMediaType.audio` |
| `addSection(type: 'artist')` | `addSection(type: PlexLibraryType.music)` |
| `firstCharacters(type: '9')`, `collections.create(type: '9')` | `type: PlexMetadataType.album` |
| `createMarker(type: 'intro')` | `createMarker(type: PlexMarkerType.intro)` |
| `startAudioTranscode(protocol: 'dash')`, `universalVideoUrl(protocol: 'hls')` | `protocol: PlexStreamingProtocol.dash` |
| `library.tags()`, `sectionCommon(sectionId: s)` | `tags(type: …)`, `sectionCommon(sectionId: s, type: …)`: the server answers 400 without a type |

## Typed answers

| 0.2.x | 0.3.0 |
| --- | --- |
| `downloadQueue.create()`, `get()` → map | `PlexDownloadQueue` |
| `downloadQueue.items()`, `item()` → map | `PlexDownloadQueueItem` (`status`, `error`, `decision`) |
| `downloadQueue.itemDecision()` → map | `PlexTranscodeDecision` |
| `downloadQueue.itemMedia()` | `itemMediaUrl()`: the route answers the file |
| `liveTv.sessions()`, `liveSession()` → maps | `PlexMetadata` |
| `liveTv.dvrs()`, `dvrs.get()` → maps | `PlexDvr` (`key`, `devices`) |
| `devices.grabbers()`, `list()`, `discover()`, `add()`, `details()`, `channels()` → maps | `PlexMediaGrabber`, `PlexTunerDevice`, `PlexDeviceChannel` |
| `subscriptions.list()`, `get()`, `create()`, `template()` → maps | `PlexMediaSubscription` |
| `subscriptions.scheduledRecordings()` → map | `PlexMediaGrabOperation` |
| `epg.*` → maps | `PlexEpgCountry`, `PlexEpgLanguage`, `PlexLineup`, `PlexEpgChannel`, `PlexChannelMapping` |
| `library.tags()`, `matches()`, `person()` → maps | `PlexTag`, `PlexMetadata`, `PlexPerson` |
| `library.sectionDetails()` → map | `PlexSectionDetails` (`views`) |
| `playlists.generators()` → maps, `generators.first['id']` | `PlexPlayQueueGenerator`, `generators.first.id` |
| `updater.status()` → map | `PlexUpdaterStatus` |
| `server.securityResources()`, `backgroundTasks()` → maps | `PlexSecurityResource`, `PlexTranscodeJob` |
| `providers.list()`, `add()` → map | `PlexMediaProvider` |
| `streaming.lyrics()` → `String?` | `PlexLyrics?`: `.text` for the old string, `.lines` for the LRC lines |

Each model keeps its entry in `raw`.

A lookup returns `null` when the answer holds nothing, and a create
throws a `parse` error (`subscriptions.create()` returns `null` too):

| 0.2.x | 0.3.0 |
| --- | --- |
| `subscriptions.get()`, `create()` → map | `PlexMediaSubscription?` |
| `devices.details()` → map | `PlexTunerDevice?` |
| `dvrs.get()` → map | `PlexDvr?` |
| `downloadQueue.get()`, `item()` → map | `PlexDownloadQueue?`, `PlexDownloadQueueItem?` |
| `liveTv.liveSession()` → map | `PlexMetadata?` |
| `library.person()` → map | `PlexPerson?` |

The maps the package still returns
(`autocomplete()`, `sectionCommon()`, `sectionPreferences()`,
`streamLoudness()` and a few other admin reads) are unchanged.

## Ids and bitrates

| 0.2.x | 0.3.0 |
| --- | --- |
| `downloadQueue.items(queueId: '1')`, `remove(queueId: '1', itemId: '2')` | `queueId: 1`, `itemId: 2`: the ids are `int`, as `PlexDownloadQueue.id` is |
| `playlists.generatorItems(generatorId: '4')`, `reprocessGenerator(generatorId: '4', …)` | `generatorId: generator.id` (an `int`) |
| `startAudioTranscode(maxBitrateKbps: 128)`, `musicProfileExtra(maxBitrateKbps: 128, …)` | `maxAudioBitrateKbps: 128` |
| `universalVideoUrl(videoBitrate: 8000, audioBitrate: 256)` | `maxVideoBitrateKbps: 8000, maxAudioBitrateKbps: 256` |

## plex.tv calls and tokens

`account.tokenDetails()` and `connectedUsers()` ask plex.tv now; the
server routes they called answered nothing useful.

| 0.2.x | 0.3.0 |
| --- | --- |
| `account.tokenDetails()` → map of the server | `PlexUser` the server token belongs to |
| `account.connectedUsers()` → maps of the server | `PlexAccountUser`, with the servers shared |

`connect(url, accessToken: t)` used to replace the only token, so plex.tv
calls afterwards carried the server's token. The token it replaces is now
kept as `accountToken` and plex.tv calls send it. Code that relied on the
old behaviour sets it apart with `setAccountToken()`. `clearSession()`
also drops the account token and any JWT session.

## New error type

`PlexErrorType.passRequired` is new: a refusal of remote video playback
for want of a Plex Pass or Remote Watch Pass. It is not an auth error. A
`switch` over `PlexErrorType` must handle it. `498` (plex.tv's "token
expired") is an `auth` error.

`PlexException.path` and `message` show `REDACTED` for the value of an
`X-Plex-Token`, `deviceJWT` or `pin` query parameter. Code that read the
token back from an exception's path reads it from the client instead.

## Moving to JWT sign-in (optional)

A legacy token keeps working. To move an existing sign-in to the 7-day
JWT that the client refreshes on its own:

```dart
final key = await PlexDeviceKey.generate();
await plex.account.registerJwtKey(key: key, token: legacyToken);
await plex.useJwt(PlexJwtSession(key: key, onChanged: persist));
```

New sign-ins use `createJwtPin()` and `pollJwtPin()` instead of
`createPin()` and `pollPin()`. See the Client and sign-in topic.

## Connecting

`bestConnection()` keeps its name and now follows `rankedConnections()`
(local, remote, relay; HTTPS before HTTP; IPv4 before IPv6), still without
checking that the connection answers. `connectToResource()` checks:

| 0.2.x | 0.3.0 |
| --- | --- |
| `plex.connect(server.bestConnection()!.uri, accessToken: server.accessToken)` | `await plex.connectToResource(server)` |

# Migrating to 0.2.0

0.2.0 replaces Dio with `package:http`, names every id, and returns typed
models where 0.1 returned maps. Most apps need the first three sections.

## The transport is package:http

`PlexClient` takes any `http.Client`, or none for the default `dart:io`
one. Dio types are gone from the API.

| 0.1.x | 0.2.0 |
| --- | --- |
| `PlexClient(credentials: c, dio: myDio)` | `PlexClient(credentials: c, httpClient: myClient)` |
| Dio's `Response<T>`, `ResponseType`, `CancelToken` | `PlexResponse<T>`, `PlexResponseType`, `PlexCancelToken` |
| `on DioException`, `PlexException.fromDio` | `on PlexException` |
| `plex.fetchBytes(url)` | `plex.requestBytes(url)` |
| `e.isRetriable` | `e.isNetworkFailure`, or `e.isTransient` to include 5xx and 429 |

`res.data` keeps its shape: `plex.get<Map<String, Object?>>(path)` returns
a `PlexResponse<Map<String, Object?>>`.

Tests that injected a Dio `HttpClientAdapter` inject an `http.Client`
instead (`MockClient` from `package:http/testing.dart`, or a `BaseClient`
subclass) and read `request.url`.

To cancel what a page started, use a view of the client:

```dart
final token = PlexCancelToken();
final page = plex.withCancelToken(token);
final albums = await page.library.children(ratingKey: artistKey);
token.cancel(); // every pending call of the view fails with isCancelled
```

## Every id is a named parameter

Ids were positional in some methods and named in others. All are named.

| 0.1.x | 0.2.0 |
| --- | --- |
| `plex.library.item(key)` | `plex.library.item(ratingKey: key)` |
| `plex.library.children(key)` | `plex.library.children(ratingKey: key)` |
| `plex.playlists.items(id)`, `delete(id)` | `plex.playlists.items(playlistId: id)`, `delete(playlistId: id)` |
| `plex.playback.scrobble(key)` | `plex.playback.scrobble(ratingKey: key)` |
| `plex.streaming.stopUniversal(session)` | `plex.streaming.stopUniversal(session: session)` |
| `plex.playQueues.clear(id)` | `plex.playQueues.clear(playQueueId: id)` |
| `plex.account.pollPin(id)` | `plex.account.pollPin(id: id)` |

The analyzer names every call to change. `preferences.set(values)` and
`library.matches(filters)` keep their positional map.

## Typed answers

| 0.1.x | 0.2.0 |
| --- | --- |
| `(await plex.server.identity())['machineIdentifier']` | `(await plex.server.identity()).machineIdentifier` |
| `server.info()` → map | `PlexServerInfo` |
| `sessions.history()` → `List<Map>` | `PlexMediaContainer<PlexHistoryEntry>`: `.items`, `.totalSize` |
| `activities.list()`, `butler.tasks()`, `preferences.all()` → maps | `PlexActivity`, `PlexButlerTask`, `PlexSetting` |
| `preferences.byId(id)` | `preferences.byId(id: id)`, `null` for an unknown id |
| `container.raw['Metadata']` | `container.items`: `raw` holds the envelope's other fields |
| `metadata.raw['Role']` | `metadata.roles` |
| `metadata.raw['playlistItemID']` | `metadata.playlistItemId` |

Each model keeps the server's map in `raw`. Maps and lists the API exposes
are `Object?` instead of `dynamic`: `raw['a']['b']` becomes
`(raw['a'] as Map<String, Object?>)['b']`.

## Final classes

Models, `PlexException`, `PlexCredentials`, `PlexFilter`,
`PlexNotification` and `PlexTranscodeDecision` are `final`: build a model
with its `fromJson` instead of extending it. `PlexClient` and the sub-APIs
stay open but gained members (`close`, `withCancelToken`,
`requestStream`, new methods), so a fake that implements one must add
them, or use `noSuchMethod`.

## Playback reporting and streaming

| 0.1.x | 0.2.0 |
| --- | --- |
| `timeline(state: 'playing', …)` | `timeline(playState: PlexPlayState.playing, …)` |
| `timeline(playQueueItemId: '7', …)` | `timeline(playQueueItemID: 7, …)` |
| `streaming.universalAudioUrl(…)` | `await streaming.startAudioTranscode(…)`: `.url`, `.decision`, `.session` |
| `nearestToTrack(excludeParentID: int.parse(key))` | `nearestToTrack(excludeParentRatingKey: key)` |
| `library.autocomplete(sectionId: s, fieldQuery: q)` | `library.autocomplete(sectionId: s, type: PlexMetadataType.track, fieldQuery: q)` |
| `PlexDVRsApi` | `PlexDvrsApi` |

The old forms of the first four, and `PlexDVRsApi`, still work and are
deprecated.

## Behavior changes

- `timeline()` throws `ArgumentError` for a duration of zero or less: the
  server never counts a play reported without its length. Send the real
  duration, or no report while it is unknown.
- `playlists.items()`, `library.children()` and `allLeaves()` throw
  `ArgumentError` for a `start` without a `size`: the server ignores a
  start alone and answers the whole list.
- `streaming.stopUniversal()` returns normally when the session is
  already gone.
- `scrobble()`, `unscrobble()`, `rate()` and `setFavorite()` are sent as
  `PUT`.
- In `request()`, an empty answer without a JSON content type is `null`,
  not `""`; a `List<int>` body is sent as bytes; query values that are not
  strings are form-encoded.
- The wait for the response headers is bounded by `connectTimeout` plus
  `receiveTimeout`. An injected client brings its own connect timeout.
