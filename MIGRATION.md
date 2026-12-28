# Migrating to 0.6.0

Your code keeps building, unless a test has a class that implements one of the sub-APIs, such as `PlexLibraryApi`. Many of them have new methods, and many methods have new optional parameters. Add those that the analyzer lists. A class that has `noSuchMethod` needs only the parameters.

If you call `library.updateSectionItems()` with a `filterExpression`, check what it changed. The server ignored the expression, so the change went to every item of that type in the section. It now goes only to the items that match. Use `filters` in its place, or `ratingKeys` if you know the items:

```dart
await plex.library.updateSectionItems(
  sectionId: music.id,
  type: PlexMetadataType.album.value,
  filters: [PlexFilter.year(1994)],
  changes: const PlexItemChanges(fields: {'studio': 'Warp'}).toArgs(),
);
```

A `filterExpression` that is not a list of `field=value`, or that has an empty value such as `title=`, now throws an `ArgumentError`. The server would have changed every item.

If you pass `mindate` or `maxdate` to `sessions.history()`, or `PlexFilter.firstCharacter()` to `library.allByType()`, you now get fewer entries. The server ignored both, and gave the whole list. `PlexFilter.firstCharacter()` works only there and in `library.countByType()`: the other calls throw a `PlexException`.

If you call `transcoder.triggerFallback()`, pass the `session` of the conversion. The server refuses the call without it.

# Migrating to 0.5.2

Your code keeps building, unless a test has a class that implements `PlexLibraryApi`. Add the new method there, `loudnessCurve()`.

If you call `library.streamLoudness()`, which always failed, use the new method. It gives the values in decibels, one every 100 ms:

```dart
final full = await plex.library.item(ratingKey: track.ratingKey);
final audio = full?.audioStream;
if (audio != null) {
  final curve = await plex.library.loudnessCurve(streamId: '${audio.id}');
}
```

# Migrating to 0.5.1

Your code keeps building, unless a test has a class that implements `PlexPlaylistsApi`. Add the new parameter of `upload()` there, `sectionId`.

If your app connects to a URL with a user name and a password, write a `/`, `?`, `#` or `@` of the password as `%2F`, `%3F`, `%23` or `%40`. The client now refuses such a URL, where it used to call the wrong address.

# Migrating to 0.5.0

You need to change your code if it looks up one thing and catches `isNotFound`, if it changes server or user while `connectToResource` is still running, or if it renews a token with `setToken`. The analyzer cannot see any of this, so search your code for these three names. It does see the last change, which is only for tests.

## Check for null instead of catching notFound

When the server does not have what you ask for, a lookup now gives `null`. It used to throw a `PlexException` with `isNotFound`.

```dart
// Before
try {
  final item = await plex.library.item(ratingKey: ratingKey);
  showDetails(item!);
} on PlexException catch (e) {
  if (!e.isNotFound) rethrow;
  removeFromScreen(ratingKey);
}

// After
final item = await plex.library.item(ratingKey: ratingKey);
if (item == null) {
  removeFromScreen(ratingKey);
} else {
  showDetails(item);
}
```

Other errors are still thrown. These are the lookups that changed:

| API | Lookups |
| :--- | :--- |
| `library` | `item()`, `person()` |
| `liveTv` | `liveSession()` |
| `dvrs` | `get()` |
| `devices` | `details()` |
| `downloadQueue` | `get()`, `item()` |
| `subscriptions` | `get()` |
| `preferences` | `byId()` |
| `sessions` | `historyItem()` |
| `streaming` | `lyrics()` |

For a subscription it does not know, the server answers `401`, so `subscriptions.get()` still throws an `auth` error there.

## Ignore the connection you replaced

Before, two calls of `connectToResource` ran side by side, and the client could end up on the server the user had left. Now the last choice wins. An attempt that is still running ends with `isCancelled` when your app connects to another server, changes the token or signs out:

```dart
try {
  await plex.connectToResource(server);
} on PlexException catch (e) {
  if (e.isCancelled) return; // another server was chosen meanwhile
  showError(e.message);
}
```

`baseUrl`, `token` and `connection` now change when the new server has accepted the token. Until then, and if the connection fails, the client stays on the server it had.

## Renew tokens with tokenRenewer

After `setToken` with another value, a request that is already on its way is not sent again, because the client cannot tell a newer token from another user. If the server refuses it, you get the `auth` error. To replace a token that has expired, return the new one from `tokenRenewer`, and the request goes out again with it:

```dart
plex.tokenRenewer = (refused) => refreshToken();
```

`setToken`, `setAccountToken` and `connect` also throw a `state` error for a token that cannot be sent, such as one that ends with a line break. The error used to come from the first request.

## Add the new members to your test classes

If your tests have a class that implements one of the sub-APIs, add the new members: `delete()` to `collections`, `items()` to `library` and `get()` to `playQueues`. `startAudioTranscode()` of `streaming` has a new parameter, `container`.

# Migrating to 0.4.0

You need to change your code if it reads `raw`, or if it still calls a method that 0.3 marked as deprecated. The analyzer points out both.

## Turn on raw if you use it

Every model had a `raw` map with the whole JSON the server sent. It took most of the memory of a large library, so it is now `null` unless you ask for it. First see if the value you need has a field of its own. If it does not, turn `raw` on when your app starts:

```dart
PlexClient.keepRaw = true;
```

Then allow for `null` where you read it:

```dart
track.raw['musicAnalysis']  // before
track.raw?['musicAnalysis'] // after
```

The events and `PlexTranscodeDecision` keep `raw` in any case.

## Replace the methods that are gone

| Before | Now |
| :--- | :--- |
| `plex.account.friends()` | `plex.account.connectedUsers()` |
| `plex.streaming.universalVideoUrl()` | `await plex.streaming.startVideoTranscode()` |
| `plex.transcoder.startUrl()` | `plex.streaming.startVideoTranscode()` or `startAudioTranscode()` |

## What behaves differently

When two parts of your app ask for the same thing at the same time, the client sends one request and gives both the answer. You will only notice in tests that count requests. To send each one:

```dart
PlexClient(credentials: credentials, coalesceGets: false);
```

# Migrating to 0.3.1

Your code keeps building, and most apps have nothing to do. You need to act if your app stores the numbers of `PlexMetadataType`, or if it sends the token to other servers.

## Check stored photo types

The values of photos and photo albums were the wrong way round. `PlexMetadataType.photo` is now 13 and `photoAlbum` is 14, as on the server. Code that uses the names needs no change, and `allByType(type: PlexMetadataType.photo)` now returns photos instead of albums. If your app stored `photo.value` or `photoAlbum.value`, swap the stored numbers.

## Send the token to other servers yourself

The token goes only to the server you are connected to and to plex.tv. If you request a full URL on another host and it needs the token, add the header:

```dart
await plex.request<List<int>>(
  'https://other.example.com/file',
  absoluteUrl: true,
  responseType: PlexResponseType.bytes,
  extraHeaders: {'X-Plex-Token': token},
);
```

The same server at another address counts as another host. To use that address, call `connectTo()`.

## What behaves differently

- **Errors come sooner.** `library.streamUrl()`, `images.transcodeUrl()` and the other methods that build a URL throw a `state` error before you are connected, instead of giving a URL that cannot work. `connect()` does the same for a URL without `http://` or `https://`.
- **An empty id throws** an `ArgumentError`, before anything is sent.
- **`server.ping()` throws when it is cancelled.** It still answers `false` when the server does not reply.
- **`connectEventSource()` ends after 60 seconds of silence**, with a `timeout` error. From 0.3.3 it is 30. Pass `idleTimeout: null` to wait forever.
- **`PlexClient.close()` also closes the notifications.**
- **`PlexHomeUser.protected` means that the user has a PIN.** An account with only a password no longer counts.

`account.friends()`, `streaming.universalVideoUrl()` and `transcoder.startUrl()` still work in 0.3 and are gone in 0.4.0. The chapter above has their replacements.

# Migrating to 0.3.0

You need Dart 3.10. You need to change your code if it sorts lists, reads answers that were maps, or uses something that 0.2 marked as deprecated. The analyzer points out most of it. Your users stay signed in.

## Replace what is gone

| Before | Now |
| :--- | :--- |
| `PlexDVRsApi` | `PlexDvrsApi` |
| `error.isRetriable` | `error.isNetworkFailure`, or `error.isTransient` to include a busy server |
| `timeline(state: 'playing')` | `timeline(playState: PlexPlayState.playing)` |
| `timeline(playQueueItemId: '7')` | `timeline(playQueueItemID: 7)` |
| `streaming.universalAudioUrl()` | `await streaming.startAudioTranscode()` |
| `nearestToTrack(excludeParentID: 2)` | `nearestToTrack(excludeParentRatingKey: '2')` |
| `nearestToTrack(excludeGrandparentID: 1)` | `nearestToTrack(excludeGrandparentRatingKey: '1')` |

## Use types instead of strings

| Before | Now |
| :--- | :--- |
| `sort: 'titleSort:asc'` | `sort: PlexSort.titleSort.asc` |
| `sort: 'viewedAt:desc'` | `sort: const PlexSort('viewedAt').desc` |
| `type: 'audio'` for playlists and play queues | `type: PlexMediaType.audio` |
| `addSection(type: 'artist')` | `addSection(type: PlexLibraryType.music)` |
| `type: '9'` in `firstCharacters()` and `collections.create()` | `type: PlexMetadataType.album` |
| `createMarker(type: 'intro')` | `createMarker(type: PlexMarkerType.intro)` |
| `protocol: 'dash'` | `protocol: PlexStreamingProtocol.dash` |

`library.tags()` and `sectionCommon()` now require a `type`, because the server refuses the request without it.

## Rename ids and bitrates

| Before | Now |
| :--- | :--- |
| `downloadQueue.items(queueId: '1')` | `downloadQueue.items(queueId: 1)`, and `itemId` is a number too |
| `downloadQueue.itemMedia()` | `downloadQueue.itemMediaUrl()` |
| `playlists.generatorItems(generatorId: '4')`, `reprocessGenerator()` | `generatorId: 4` |
| `maxBitrateKbps:` in `startAudioTranscode()` and `musicProfileExtra()` | `maxAudioBitrateKbps:` |
| `videoBitrate:` and `audioBitrate:` in `universalVideoUrl()` | `maxVideoBitrateKbps:` and `maxAudioBitrateKbps:`. The method is gone in 0.4.0: use `startVideoTranscode()` |

## Read models instead of maps

The methods of `downloadQueue`, `liveTv`, `dvrs`, `devices`, `subscriptions`, `epg`, `updater` and `providers` now return models. So do `library.tags()`, `matches()`, `person()` and `sectionDetails()`, `playlists.generators()`, `server.securityResources()` and `backgroundTasks()`. Replace the key with the field:

```dart
final id = generators.first['id']; // before
final id = generators.first.id;    // after
```

For a value without a field, read `raw`. From 0.4.0 you have to turn it on.

`streaming.lyrics()` returns `PlexLyrics` instead of a string: read `.text` for the whole text, or `.lines` for the timed lines.

These now give `null` when the server has nothing to return: `subscriptions.get()` and `create()`, `devices.details()`, `dvrs.get()`, `downloadQueue.get()` and `item()`, `liveTv.liveSession()` and `library.person()`.

## Handle the new error

`PlexErrorType.passRequired` means that playback was refused because it needs a Plex Pass or a Remote Watch Pass. A `switch` over `PlexErrorType` needs a case for it.

## Check calls to plex.tv

- `account.tokenDetails()` returns a `PlexUser`, and `account.connectedUsers()` a list of `PlexAccountUser`. Both now ask plex.tv.
- `connect(accessToken:)` used to replace your only token. Now the client keeps the token it had for plex.tv, as `accountToken`. To use another one, call `setAccountToken()`.
- `clearSession()` forgets the account token too.

## What behaves differently

- **`bestConnection()` has a fixed order.** Local addresses come first, then remote ones, then the relay. It does not check that the address answers. `await plex.connectToResource(server)` does, and is the better choice.
- **Error messages show `REDACTED`** in place of your tokens.

If your tests have a class that implements `PlexClient` or one of the sub-APIs, add the new members.

You can also move to the new sign-in, whose token the client renews by itself. This is optional, and the [Client and sign-in](https://pub.dev/documentation/dart_plex/latest/topics/Client%20and%20sign-in-topic.html) guide explains it.

# Migrating to 0.2.0

Every app has something to change: ids are now named parameters. The analyzer points out almost all of it.

## Replace Dio

The package now uses `package:http`. If you never passed a `Dio` and never caught its errors, go on to the next section.

| Before | Now |
| :--- | :--- |
| `PlexClient(dio: myDio)` | `PlexClient(httpClient: myClient)` |
| `Response<T>`, `ResponseType`, `CancelToken` | `PlexResponse<T>`, `PlexResponseType`, `PlexCancelToken` |
| `on DioException`, `PlexException.fromDio` | `on PlexException` |
| `plex.fetchBytes(url)` | `plex.requestBytes(url)` |

In tests, pass a `MockClient` from `package:http/testing.dart` where you had an `HttpClientAdapter`.

## Name every id

| Before | Now |
| :--- | :--- |
| `library.item(key)` | `library.item(ratingKey: key)` |
| `library.children(key)` | `library.children(ratingKey: key)` |
| `playlists.items(id)` | `playlists.items(playlistId: id)` |
| `playlists.delete(id)` | `playlists.delete(playlistId: id)` |
| `playback.scrobble(key)` | `playback.scrobble(ratingKey: key)` |
| `streaming.stopUniversal(session)` | `streaming.stopUniversal(session: session)` |
| `playQueues.clear(id)` | `playQueues.clear(playQueueId: id)` |
| `account.pollPin(id)` | `account.pollPin(id: id)` |
| `preferences.byId(id)` | `preferences.byId(id: id)`, which gives `null` for an unknown id |

The same goes for every other method. Only `preferences.set()` and `library.matches()` still take their map without a name.

## Read models instead of maps

| Before | Now |
| :--- | :--- |
| `(await server.identity())['machineIdentifier']` | `(await server.identity()).machineIdentifier` |
| `container.raw['Metadata']` | `container.items` |
| `metadata.raw['Role']` | `metadata.roles` |
| `metadata.raw['playlistItemID']` | `metadata.playlistItemId` |

`server.info()`, `activities.list()`, `butler.tasks()` and `preferences.all()` return models in the same way. `sessions.history()` gives a `PlexMediaContainer`: go through its `.items`.

The maps that are left hold `Object?` instead of `dynamic`, so a nested value needs a cast: `(raw['a'] as Map<String, Object?>)['b']`.

## Send the duration with every report

`playback.timeline()` throws an `ArgumentError` for a duration of zero or less, because the server never counts such a play. While you do not know the duration yet, send no report.

## Add the parameters that are missing

| Before | Now |
| :--- | :--- |
| `library.autocomplete(sectionId: id, fieldQuery: text)` | Add `type: PlexMetadataType.track` |
| `playlists.items(playlistId: id, start: 100)` | Add `size: 100`. The same goes for `library.children()` and `allLeaves()` |

## What behaves differently

- **`streaming.stopUniversal()` does not fail** when the session is already gone.
- **`request()` gives `null` for an empty answer**, instead of an empty string.
- **Models are `final`.** Create them with `fromJson` instead of extending them.

If your tests have a class that implements `PlexClient` or one of the sub-APIs, add the new members.

`isRetriable`, `universalAudioUrl()`, `PlexDVRsApi`, `timeline(state:)` and the old parameters of `nearestToTrack()` still work in 0.2 and are gone in 0.3.0. The chapter above has their replacements.
