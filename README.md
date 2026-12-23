<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/banner_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/banner_light.svg" width="100%" alt="dart_plex. Plex Media Server client for Dart and Flutter."></picture>

<p>
<a href="https://pub.dev/packages/dart_plex"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_pub_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_pub_light.svg" width="92" alt="pub 0.4.1"></picture></a>
<a href="https://plexapi.dev"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_engine_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_engine_light.svg" width="128" alt="Plex server 1.43"></picture></a>
<a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_license_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_license_light.svg" width="120" alt="BSD-3-Clause"></picture></a>
<a href="https://github.com/ales-drnz/dart_plex"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_stars_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_stars_light.svg" width="64" alt="Star"></picture></a>
<a href="https://discord.gg/g2Qf4Mq9MP"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_discord_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_discord_light.svg" width="86" alt="Discord"></picture></a>
<a href="https://www.patreon.com/cw/ales_drnz"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_patreon_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_patreon_light.svg" width="86" alt="Patreon"></picture></a>
<a href="https://www.buymeacoffee.com/ales.drnz"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_coffee_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/badge_coffee_light.svg" width="136" alt="Buy Me a Coffee"></picture></a>
</p>

A typed client for Plex Media Server and plex.tv, in plain Dart. It covers sign-in, server discovery, libraries, playlists, streaming, playback reporting and live TV, and runs on every platform, the web included. It builds the stream URLs and leaves playback to your audio engine, such as [mpv_audio_kit](https://pub.dev/packages/mpv_audio_kit).

<p><a href="#documentation"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_guides_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_guides_light.svg" width="114" alt="Guides"></picture></a><a href="https://pub.dev/documentation/dart_plex/latest/"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_api_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_api_light.svg" width="160" alt="API reference"></picture></a><a href="https://pub.dev/packages/dart_plex/changelog"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_changelog_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/link_changelog_light.svg" width="140" alt="Changelog"></picture></a></p>

```sh
dart pub add dart_plex
```

```dart
await plex.connectToResource(server);
final albums = await plex.library.allByType(sectionId: '1', type: .album);
```

---

## Features

<table>
<tr>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_1.svg" width="28" align="absmiddle" alt=""></picture> PIN sign-in with a device key</h3>
<p>The user approves a PIN on plex.tv. <code>useJwt</code> renews the 7-day token with your Ed25519 key, with no new sign-in.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_1_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_1_light.svg" width="100%" alt="The four calls of the PIN sign-in: createJwtPin with an Ed25519 key, authAppUrl for the browser, pollJwtPin once a second, useJwt. The token lasts seven days and is renewed in the last one"></picture>
</td>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_2.svg" width="28" align="absmiddle" alt=""></picture> The best address of a server</h3>
<p><code>findConnection</code> asks the local, remote and relay addresses together, and takes the best ranked one that answers.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_2_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_2_light.svg" width="100%" alt="Bars of time for four addresses of one server probed together: the relay answers at 120 ms, then a grace as long lets a better one answer. At 240 ms the remote https address, rank 4, is taken"></picture>
</td>
</tr>
<tr></tr>
<tr>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_3.svg" width="28" align="absmiddle" alt=""></picture> Filters on the server</h3>
<p>A <code>PlexFilter</code> becomes part of the query, with six operators, so only the matching items come back.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_3_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_3_light.svg" width="100%" alt="Three typed filters and what each one sends: genre=6, year&gt;&gt;=2009, unwatched=1, in one GET request to the section"></picture>
</td>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_4.svg" width="28" align="absmiddle" alt=""></picture> Direct file, HLS or DASH</h3>
<p><code>startAudioTranscode</code> and <code>startVideoTranscode</code> give a URL for your player. <code>directFileUrl</code> gives the file on the server.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_4_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_4_light.svg" width="100%" alt="What each protocol gives for audio and for video: HLS start.m3u8, DASH start.mpd, HTTP start.mkv for video only. directFileUrl gives the original file"></picture>
</td>
</tr>
<tr></tr>
<tr>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_5.svg" width="28" align="absmiddle" alt=""></picture> Playback reports</h3>
<p><code>playback.timeline</code> tells the server what plays. It counts the play, and play queues live on the server.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_5_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_5_light.svg" width="100%" alt="The position of a track of 60 seconds, reported every 10 seconds, with a threshold at half. Stopped at the half or above, the play counts: viewCount goes up, lastViewedAt is set and the history has a new entry"></picture>
</td>
<td width="50%" valign="top">
<h3><picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/icon_6.svg" width="28" align="absmiddle" alt=""></picture> Live events</h3>
<p>The server sends play states, library changes and tasks, which arrive as <code>PlexEvent</code>, a sealed class.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_6_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/feature_6_light.svg" width="100%" alt="Five kinds of notification frame and the class each one becomes: PlexPlaySessionEvent, PlexLibraryItemEvent, PlexActivityEvent, PlexStatusEvent and PlexUnknownEvent"></picture>
</td>
</tr>
</table>

---

## Install

```yaml
dependencies:
  dart_plex: ^0.4.1
```

Needs Dart 3.10 or later. Tested against Plex Media Server 1.43.2 and 1.43.6. It has no native code. Android needs the `INTERNET` permission, and macOS the `com.apple.security.network.client` entitlement.

---

## Quick start

```dart
final plex = PlexClient(
  credentials: const PlexCredentials(
    clientIdentifier: 'PUT-YOUR-UUID-HERE', // stable per install
    product: 'MyApp',
    version: '1.0.0',
    device: 'iPhone',
    deviceName: 'My iPhone',
    platform: 'iOS',
  ),
);

// The user approves the PIN in a browser. Keep the key: it signs the renewals.
final key = await PlexDeviceKey.generate();
var pin = await plex.account.createJwtPin(key: key);
openBrowser(plex.account.authAppUrl(pin));
while (!pin.isAuthenticated) {
  await Future<void>.delayed(const Duration(seconds: 1));
  pin = await plex.account.pollJwtPin(id: pin.id, key: key);
}
await plex.useJwt(
  PlexJwtSession(key: key, token: PlexJwt.parse(pin.authToken!)),
);

final servers = await plex.account.fetchResources();
await plex.connectToResource(servers.firstWhere((server) => server.owned));

print((await plex.library.sections()).map((section) => section.title));
```

The client holds your app, the server and the token. Each part of Plex is a group on it, such as `plex.library` or `plex.streaming`.

`connectToResource` tries every address of the server at once and keeps the best one that answers. See [Client and sign-in](https://pub.dev/documentation/dart_plex/latest/topics/Client%20and%20sign-in-topic.html).

---

## Working with the client

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_library_music.svg" width="28" align="absmiddle" alt=""></picture> Browsing a library

```dart
final page = await plex.library.allByType(
  sectionId: music.id,
  type: PlexMetadataType.album,
  filters: [PlexFilter.genre(6), PlexFilter.yearAfter(2009)],
  sort: PlexSort.addedAt.desc,
);
print('${page.items.length} of ${page.totalSize}');
```

See [Library](https://pub.dev/documentation/dart_plex/latest/topics/Library-topic.html) for sections, collections, editing and sonic radio.

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_play_arrow.svg" width="28" align="absmiddle" alt=""></picture> Streaming a track

```dart
final transcode = await plex.streaming.startAudioTranscode(
  ratingKey: track.ratingKey,
  session: sessionId, // one per playback
  maxAudioBitrateKbps: 192,
);
print(transcode.url); // hand it to your audio engine
```

`directFileUrl()` gives the original file. While a transcode is paused, `pingUniversal()` every 30 seconds keeps it alive. See [Streaming](https://pub.dev/documentation/dart_plex/latest/topics/Streaming-topic.html).

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_history.svg" width="28" align="absmiddle" alt=""></picture> Reporting a play

```dart
await plex.playback.timeline(
  ratingKey: track.ratingKey,
  playState: PlexPlayState.playing,
  timeMs: 42000,
  durationMs: track.durationMs!,
);
```

Send it on every change of state and every 10 seconds while playing. See [Playback and play queues](https://pub.dev/documentation/dart_plex/latest/topics/Playback%20and%20play%20queues-topic.html) for when a play counts.

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_playlist_play.svg" width="28" align="absmiddle" alt=""></picture> Playlists

```dart
final playlist = await plex.playlists.create(
  title: 'My Mix',
  type: PlexMediaType.audio,
  machineIdentifier: machineId,
  itemRatingKeys: const ['12345', '12346'],
);
```

See [Playlists](https://pub.dev/documentation/dart_plex/latest/topics/Playlists-topic.html) for editing, smart playlists and import.

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_bolt.svg" width="28" align="absmiddle" alt=""></picture> Live events

```dart
final events = plex.notifications.connectEventSource().events();
events.listen((event) {
  if (event is PlexActivityEvent && event.isLibraryScan && event.isEnded) {
    reloadLibrary();
  }
}, onError: (Object e) {}, onDone: showOffline); // the connection is closed
```

See [Events and downloads](https://pub.dev/documentation/dart_plex/latest/topics/Events%20and%20downloads-topic.html).

### <picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/title_error.svg" width="28" align="absmiddle" alt=""></picture> Errors

```dart
try {
  await plex.library.sections();
} on PlexException catch (e) {
  if (e.isAuthError) return signInAgain();
  if (e.isTransient) return tryLater(e.retryAfter);
  rethrow;
}
```

Retries are off by default, and a `PlexRetryPolicy` turns them on. See [Errors and paging](https://pub.dev/documentation/dart_plex/latest/topics/Errors%20and%20paging-topic.html).

---

## How it works

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/architecture_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/architecture_light.svg" width="100%" alt="PlexClient sends each request through one connection: join, retry if you allow it, renew the token, send. Answers of 50 KB or more become typed models on a background isolate, smaller ones on yours. Events come on a connection of their own"></picture>

Answers of 50 KB or more are decoded and turned into objects on a background isolate. On the web, which has no isolates, the work runs in place.

---

## Limits

- No playback and no cache: the client returns URLs and typed answers.
- Live TV has not been tested with a real tuner.
- The file helpers in `io.dart` are not there on the web.

---

## Documentation

The guides:

- [Client and sign-in](https://pub.dev/documentation/dart_plex/latest/topics/Client%20and%20sign-in-topic.html): the client, credentials, the HTTP stack, tests, JWT and PIN sign-in, Plex Home, the watchlist and connecting to a server
- [Server](https://pub.dev/documentation/dart_plex/latest/topics/Server-topic.html): identity, activities, butler tasks, settings and administration
- [Library](https://pub.dev/documentation/dart_plex/latest/topics/Library-topic.html): sections, items, filters, collections, editing and sonic radio
- [Playlists](https://pub.dev/documentation/dart_plex/latest/topics/Playlists-topic.html): listing, creating and editing playlists, smart playlists and import
- [Search](https://pub.dev/documentation/dart_plex/latest/topics/Search-topic.html): hub, section, flat and voice search
- [Playback and play queues](https://pub.dev/documentation/dart_plex/latest/topics/Playback%20and%20play%20queues-topic.html): timeline reports, ratings, sessions, history and play queues
- [Streaming](https://pub.dev/documentation/dart_plex/latest/topics/Streaming-topic.html): audio and video transcodes, the remote-streaming pass, direct files, lyrics and loudness
- [Images and hubs](https://pub.dev/documentation/dart_plex/latest/topics/Images%20and%20hubs-topic.html): resized artwork, cache keys, UltraBlur and hubs
- [Live TV](https://pub.dev/documentation/dart_plex/latest/topics/Live%20TV-topic.html): live sessions, DVRs, recording rules, tuners and the guide
- [Errors and paging](https://pub.dev/documentation/dart_plex/latest/topics/Errors%20and%20paging-topic.html): typed errors, cancellation, retries and paging
- [Events and downloads](https://pub.dev/documentation/dart_plex/latest/topics/Events%20and%20downloads-topic.html): notifications, typed events, downloads and download queues
- [Raw requests](https://pub.dev/documentation/dart_plex/latest/topics/Raw%20requests-topic.html): `request()`, `requestBytes()` and `requestStream()`

And also:

- [API reference](https://pub.dev/documentation/dart_plex/latest/): every class and method
- [Example](example/)
- [CHANGELOG](CHANGELOG.md) and [MIGRATION](MIGRATION.md)

---

## The ecosystem

The four packages share one style and work on their own. Together they take a track from a server to the speaker.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/ecosystem_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/ecosystem_light.svg" width="100%" alt="dart_jellyfin and dart_plex give the URLs of the music on a Jellyfin or Plex server, dart_smb2 the files on a NAS or a PC. mpv_audio_kit plays them on phones, computers, TVs, watches and the web"></picture>

---

## Star history

<a href="https://star-history.com/#ales-drnz/mpv_audio_kit&ales-drnz/dart_smb2&ales-drnz/dart_jellyfin&ales-drnz/dart_plex&Date"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/stars_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/stars_light.svg" width="100%" alt="GitHub stars on 2026-12-23: mpv_audio_kit 49, dart_smb2 10, dart_jellyfin 2, dart_plex 1"></picture></a>

---

## License

BSD-3-Clause.

Plex is a trademark of Plex, Inc. dart_plex is not affiliated with it.

If these packages help you, you can support the work on [Patreon](https://www.patreon.com/cw/ales_drnz) or [Buy Me a Coffee](https://www.buymeacoffee.com/ales.drnz).

<p><a href="https://ales-drnz.com"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/foot_author_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/foot_author_light.svg" width="50%" alt="Alessandro Di Ronza"></picture></a><a href="https://claude.com/claude-code"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/foot_claude_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/foot_claude_light.svg" width="50%" alt="Made with Claude"></picture></a></p>
