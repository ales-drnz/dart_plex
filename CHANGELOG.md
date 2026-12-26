## [0.5.0] - 26-12-2026

**Breaking**
- Looking up one thing the server does not have gives `null` instead of a `notFound` error. See [MIGRATION.md](MIGRATION.md).
- `connectToResource()` ends with `cancelled` when your app chooses another server or user before it has finished. See [MIGRATION.md](MIGRATION.md).
- A request in flight is not sent again after `setToken()`. See [MIGRATION.md](MIGRATION.md).

**Added**
- `library.items()` reads several items by their keys, in the order you ask for.
- `collections.delete()` deletes a collection.
- `playQueues.get()` reads a queue with its total, its version and the selected item. A long queue comes in part.
- `startAudioTranscode()` takes a `container`, such as `mp4` over HLS.
- `PlexMetadata` has `guids`, `contentRating`, `audienceRating`, `studio` and `tagline`.
- `PlexMetadata` has `smart`, `playlistType` and `composite`, the cover of a playlist.
- `PlexStream` has `index`, `isForced`, `isHearingImpaired`, `width` and `height`, and `PlexMedia` has `videoResolution`.
- `PlexMetadata` has `duration` and `viewOffset` as a `Duration`.
- `webSocketConnector` opens the notifications WebSocket your way, for a certificate of your own or a proxy.
- Responses have `finalUri`, the address that answered after any redirects.
- `isCertificateError` on the exception tells a refused certificate apart, and the retry policy does not repeat it.

**Changed**
- `connectToResource()` moves the client only once the new server has accepted the token.
- Two equal calls of `connectToResource()` at the same time share one attempt.
- A token that cannot be sent, such as one with a line break, is a `state` error that does not show it.
- `library.deleteSectionCollection()`, which only emptied the collection, is deprecated. Use `collections.delete()`.
- `PlexServerInfo.musicAnalysis`, which was always `false`, is deprecated. Use `musicAnalysisValue`.
- A `GET` sent with `coalesce: false` is no longer repeated by the retry policy.
- Behind a redirect from `http` on port 80 to `https` on port 443 of the same host, reads keep the token, and a write fails with an error that names the new address.
- `ping()` is true only when the answer names a server.

**Fixed**
- A device name with an accent, a curly quote or another script no longer makes every request fail.
- Two filters on the same field are now both sent, and an item must match both.
- `PlexMarker.id` is no longer `null`, so you can edit and delete a marker.
- A user refused while another user's token is being renewed no longer gets that user's token.
- `connectToResource()` works with a resource fetched before the last JWT refresh.
- `connectToResource()` keeps the token of the account when it has to use the one plex.tv lists for the server.
- Cancelling a view stops `connectToResource()` and `findConnection()` at once.
- A request that is sent again after another user has signed in no longer returns the new user's data: it fails with its own error.
- A resumed download that has to start over fails if another user has signed in meanwhile, and never goes on from the bytes of an older version.
- A user name and password in the server URL no longer appear in exceptions.

## [0.4.2] - 23-12-2026

- The images of the README and of the guides follow the theme of the page.

## [0.4.1] - 23-12-2026

- New README, guides, images and logo.

## [0.4.0] - 14-12-2026

**Breaking**
- `account.friends()`, `streaming.universalVideoUrl()` and `transcoder.startUrl()`, deprecated in 0.3.1, are gone.
- Identical requests made at the same time are sent once. This only matters to tests that count requests.
- `raw` is `null` unless you turn on `PlexClient.keepRaw`. See [MIGRATION.md](MIGRATION.md).

**Added**
- `PlexClient(coalesceGets: false)` sends every request on its own, as before.
- `server.myPlexStatus()` tells whether the server is signed in to plex.tv and reachable from outside.
- `preferences.settings()` reads the server's settings with their categories. It needs Plex Media Server 1.43.6.

**Changed**
- Models take about half the memory without `raw`.
- A page of 100 albums is parsed about seven times faster.

## [0.3.3] - 14-12-2026

**Added**
- `downloadToFile(resume: true)` goes on from where an interrupted download stopped.
- `downloadToFile(progressInterval:)` limits how often `onProgress` is called.
- `PlexPaging` can fetch the next page while you use the current one, with `prefetch: true`.
- `images.transcodeUrl()` and `images.fetch()` can ask for WebP, about a fifth of the size of a JPEG.
- `excludeElements` and `excludeFields` make library and playlist pages lighter.
- `PlexException.maintenance` tells how far a server is with its startup maintenance.
- `findConnection(grace:)` sets how long to wait for a better address once one has answered.
- `PlexClient(maxConnectionsPerHost:)` limits the connections to one server.

**Changed**
- `connectEventSource()` notices a dead connection after 30 seconds instead of 60.

**Fixed**
- `findConnection()` and `connectToResource()` no longer wait 10 seconds for an address that never answers when another one works.

## [0.3.2] - 14-11-2026

**Changed**
- Redirects that go in circles, or more than five in a row, are an `unknown` error.

**Fixed**
- A redirect to another host never takes your token there. This happened with avatars, which plex.tv redirects to Gravatar.

## [0.3.1] - 14-11-2026

**Added**
- `connectWebSocket(connectTimeout:)` gives up after 30 seconds by default, and `connectEventSource(idleTimeout:)` after 60 seconds of silence.
- `webSocketCloseCode`, `webSocketCloseReason` and `malformedFrameCount` on `notifications`.

**Changed**
- The token goes only to the connected server and to plex.tv. A full URL to another host is requested without it. See [MIGRATION.md](MIGRATION.md).
- The values of `PlexMetadataType.photo` and `photoAlbum` were swapped, and are now 13 and 14.
- URL builders throw a `state` error before `connect()`, and `connect()` throws one for a URL without `http://` or `https://`.
- An empty id throws an `ArgumentError`.
- `server.ping()` throws when it is cancelled, instead of answering `false`.
- `PlexHomeUser.protected` is true only for users with a PIN.
- `account.friends()`, `transcoder.startUrl()` and `streaming.universalVideoUrl()` are deprecated.

**Fixed**
- `collections.removeItem()` removes the item.
- `hubs.continueWatching()` is no longer always empty, and `hubs.manage()` gives the identifiers that the other calls need.
- `account.switchHomeUser()` works.
- The notifications of `connectEventSource()` have their real type.
- `PlexClient.close()` also closes the notifications.
- One date or number that cannot be read no longer fails a whole page.

## [0.3.0] - 8-11-2026

**Breaking**
- The package needs Dart 3.10.
- Downloads, live TV, recordings, tags, lyrics and the last admin calls return typed models instead of maps.
- Looking up something the server does not have gives `null`.
- Sort keys, media types and streaming protocols have types of their own instead of strings.
- `library.tags()` and `sectionCommon()` require a `type`.
- `account.tokenDetails()` and `connectedUsers()` ask plex.tv, and `connect(accessToken:)` keeps your account token for those calls.
- `PlexErrorType.passRequired` is new, so a `switch` over `PlexErrorType` needs a case for it.
- Several parameters have a new name or type, and everything deprecated in 0.2 is gone. See [MIGRATION.md](MIGRATION.md).

**Added**
- Sign-in with a plex.tv JWT, a token that lasts seven days and that the client renews by itself: `account.createJwtPin()`, `pollJwtPin()` and `PlexClient.useJwt()`.
- `connectToResource()` tries every address of a server at once and picks the best that answers.
- `PlexClient.tokenRenewer` gets a new token when the server refuses the old one.
- `streaming.startVideoTranscode()`.
- `account.homeUsers()`, `switchHomeUser()`, `watchlist()` and `devices()`.
- `PlexMetadata` has `markers`, `chapters`, `images` and `logo`.
- `PlexFilter` has filters for HDR, codecs, languages, items in progress and duplicates.
- `library.folder()`, and `PlexException.body` with the whole answer of a failed request.

**Changed**
- `PlexResource.bestConnection()` prefers local addresses, then remote ones, then the relay.
- An empty value in `extraHeaders` removes that header from the request.
- Error messages no longer contain your tokens.

## [0.2.2] - 2-11-2026

**Changed**
- The README is shorter, and the guides moved to the API reference.

## [0.2.1] - 11-10-2026

**Changed**
- The package has a new icon.

## [0.2.0] - 11-10-2026

**Breaking**
- The package uses `package:http` instead of Dio. Pass your own client as `httpClient:`.
- Every id is a named parameter.
- Many methods return typed models instead of maps, and the maps that are left hold `Object?` instead of `dynamic`.
- Models and exceptions are `final`.
- `playback.timeline()` throws an `ArgumentError` without a real duration.
- `playlists.items()`, `library.children()` and `allLeaves()` throw one for a `start` without a `size`.
- `library.autocomplete()` requires a `type`. See [MIGRATION.md](MIGRATION.md).

**Added**
- `withCancelToken()` cancels everything a page has started, and `close()` ends the client.
- `PlexRetryPolicy` repeats failed reads, if you turn it on.
- `PlexException` has `isNetworkFailure`, `isTransient`, `isNotFound`, `isCancelled` and `retryAfter`.
- `downloadToFile()`, in `package:dart_plex/io.dart`, and `requestStream()`.
- Typed events, through `stream.events()`.
- `streaming.startAudioTranscode()` converts a track, with a limit on the bitrate.
- `library.recentlyAdded()`, `grandchildren()`, `countChildren()` and `search.section()`.
- `PlexPaging` goes through long lists.
- `PlexMetadata` has fields for people, counts, dates and artwork versions, and `PlexStream` for loudness.

**Changed**
- Large answers are read on a background isolate.
- `streaming.stopUniversal()` returns normally if the session is already gone.
- `isRetriable`, `streaming.universalAudioUrl()`, `PlexDVRsApi` and `timeline(state:)` are deprecated.

**Fixed**
- `library.firstCharacters()` works, and `library.setItemArtwork(data:)` uploads the image.
- `connectEventSource()` stays open when the server is quiet.
- An answer that is cut short fails instead of coming back incomplete.

## [0.1.3] - 22-09-2026

**Added**
- `playlists.items()` takes `start` and `size`, to read a playlist page by page.

**Changed**
- Large answers are decoded on a background isolate, unless you pass your own `Dio`.

## [0.1.2] - 9-09-2026

**Fixed**
- Lyrics and notifications keep their accented characters.

## [0.1.1] - 12-08-2026

**Breaking**
- `library.allByType()` and `countByType()` take `filters: [PlexFilter.genre(6)]` instead of `filter: 'genre=6'`.
- `library.allByType()` has no `title`: use `PlexFilter.titleContains()` or `titleIs()`.
- `library.genres()` returns `PlexTag`s, and `library.filters()` returns `PlexLibraryFilter`s.
- `library.updateSectionItems()` calls its argument `filterExpression` instead of `filters`.

**Added**
- `PlexFilter` builds typed filters, for example on genre, year, rating or title.
- `library.filterValues()` lists the values that a filter can take.

**Fixed**
- Filters work: before, a filtered call returned the whole section.

## [0.1.0] - 30-06-2026

**Breaking**
- `liveTv.history()`, `subscriptions()` and `cancelSubscription()` are gone: use `sessions.history()` and `PlexClient.subscriptions`.
- `streaming.directFileUrl()` takes the file key of the item.
- `server.securityResources()` requires a `source`, and `server.transientToken()` takes no arguments and returns the token.
- `epg.bestLineup()` requires `device` and `lineupGroup`, and `epg.lineupChannels()` takes a list.
- `transcoder.imageUrl(chromaSubsampling:)` and the `type` of `subscriptions.create()` are numbers.
- `playlists.moveItem()`, `playQueues.moveItem()` and `subscriptions.reorder()` move an item to the front if you leave out `after`.
- `PlexStream.selected` means that the user chose the stream: use `isDefault` for the default of the file.
- `PlexHub.key` gives the content of a hub, and `hubKey` is for loading it again.
- `notifications.connectWebSocket()` returns a `Future`, and throws if the connection fails.

**Added**
- `library.editItem()`, `deleteMetadataItem()`, `setItemArtwork()` and `updateSectionItems()`.
- `hubs.forMetadata()`, `sessions.historyItem()`, `playlists.upload()` and `PlexClient.clearSession()`.
- `request()` and `requestBytes()` can be cancelled.

**Changed**
- `collections.create()` can make empty and smart collections, and `playQueues.create()` takes the item to start from.
- `PlexClient.fetchBytes` is deprecated: use `requestBytes`.

**Fixed**
- `addSection()` and `editSection()` apply the settings they are given.
- `isPlayable`, `isDirect` and `isTranscode` are right when the server refuses to play an item.
- `sessions.history()` applies its start and end dates.

## [0.0.2] - 25-05-2026

**Fixed**
- Small fixes.

## [0.0.1] - 25-05-2026

**Added**
- Initial release, for Plex Media Server 1.43: sign-in with a password or a PIN, libraries, playlists, play queues, artwork, audio streaming, playback reports, search and notifications.
