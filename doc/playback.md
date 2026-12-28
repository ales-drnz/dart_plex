Plex does not know what your app is playing until you tell it. Once you do, the server counts plays, remembers where the user stopped, and shows your app among the active players. This page explains how to send those reports, and then covers ratings, the list of who is playing what, and queues shared between devices.

## Reporting what plays

Send a report whenever something changes (play, pause, stop) and every 10 seconds while the track plays. On mobile data every 20 seconds is enough.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/timeline.svg" width="100%" alt="Position against time for a 60 s track with a pause from 25 to 33 s. Reports go at once at the start, the pause, the resume and the end at 68 s, and every 10 s while it plays. A lane below names the states playing, paused, playing."></picture>

```dart
Future<void> lastReport = Future.value();

/// Sends one report at a time, in order.
Future<void> report(PlexPlayState state) {
  // Read now: by the time the report leaves, the player may be further on.
  final ratingKey = track.ratingKey;
  final position = player.position.inMilliseconds;
  final duration = player.duration.inMilliseconds;
  if (duration <= 0) return lastReport; // the length is not known yet

  return lastReport = lastReport.then((_) async {
    try {
      await plex.playback.timeline(
        ratingKey: ratingKey,
        playState: state,
        timeMs: position,
        durationMs: duration,
      );
    } on PlexException {
      // A lost report should not disturb the music.
    }
  });
}

// While the track plays:
final timer = Timer.periodic(const Duration(seconds: 10), (_) {
  if (player.isPlaying) report(PlexPlayState.playing);
});

// When something changes:
await report(PlexPlayState.playing); // also when the user resumes
await report(PlexPlayState.paused);

// At the end, the timer first:
timer.cancel();
await report(PlexPlayState.stopped);
```

The reports must arrive in order. A `playing` that reaches the server after `stopped` puts the track back among the active ones. For this reason each report waits for the one before, and the timer stops first.

Here `player` stands for your own audio player. `durationMs` must be the real length of the track. Without it the server cannot tell how much was heard, so the method throws if you pass zero. Send the first report when the player knows it.

### When a play counts

The server counts a play when the user has heard about half of the track. It compares your reports with the clock, so jumping to the end and reporting `stopped` does not count.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/count.svg" width="100%" alt="The part played against time in four measured cases. A 60 s track stopped at 30 s, at 50%, is a play. Stopped at 24 s it is not, nor is a 120 s track stopped at 35 s, nor a 3 s track played in full. A play changes three fields."></picture>

When a play counts, the track's `viewCount` goes up, `lastViewedAt` changes and the play appears in the history.

## Marking as played

For a "mark as played" menu item you do not need reports. These two calls change the state directly:

```dart
await plex.playback.scrobble(ratingKey: track.ratingKey);
await plex.playback.unscrobble(ratingKey: track.ratingKey);
```

Do not use `scrobble` in place of the reports. It raises the count, but the play does not appear in the history.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/marks.svg" width="100%" alt="A table of five calls against viewCount, history and userRating. timeline() adds 1 and a history entry after half of the track, scrobble() only adds 1, unscrobble() clears the count and keeps the history, rate() sets 0 to 10, setFavorite() 10 or 0."></picture>

To move the resume point without playing, for example when the user listened on a device without a network, set it:

```dart
await plex.playback.setPosition(
  ratingKey: track.ratingKey,
  position: const Duration(minutes: 12),
);
```

`removeFromContinueWatching` takes an item off that row, and keeps its position.

## Ratings and favourites

```dart
await plex.playback.rate(ratingKey: track.ratingKey, rating: 7.5);
await plex.playback.setFavorite(ratingKey: track.ratingKey, isFavorite: true);
```

Ratings go from 0 to 10, and 0 removes the rating. Plex has no separate mark for favourites: `setFavorite` gives a 10, and `track.isFavorite` checks for it. This means that making a track a favourite replaces the rating it had, and removing the favourite leaves it with none.

## Seeing who is playing

`sessions.active()` lists everything the server is playing now, for every user:

```dart
for (final session in await plex.sessions.active()) {
  print('${session.user?.title} is playing ${session.metadata.title}');
}
```

Each session also tells you which player it runs on and whether the server is converting the file. The owner of the server can stop one, with a message that the user will see:

```dart
await plex.sessions.terminate(
  sessionId: session.sessionId!,
  reason: 'The server is about to restart',
);
```

### Playback history

```dart
final lastMonth = DateTime.now().subtract(const Duration(days: 30));

final history = await plex.sessions.history(
  mindate: lastMonth.millisecondsSinceEpoch ~/ 1000,
  sort: const PlexSort('viewedAt').desc,
  size: 100,
);

for (final play in history.items) {
  print('${play.grandparentTitle}: ${play.title}');
}
```

Dates are in seconds, not milliseconds. Pass an `accountId` to see the plays of one user only, or a `ratingKey` for those of one item. The owner of the server is 1, and `server.accounts()` lists the others.

## Controlling another player

Your app can be the remote control of a player on the server's network. The server sees a player while it is open, if its settings let others control it:

```dart
final players = await plex.players.list();

for (final player in players) {
  print('${player.name}: ${player.product}');
}
```

Then send it commands with its `id`:

```dart
await plex.players.pause(playerId: player.id);
await plex.players.seekTo(
  playerId: player.id,
  position: const Duration(minutes: 2),
);

final timelines = await plex.players.timeline(playerId: player.id);
final playing = timelines.where((t) => t.state == 'playing').firstOrNull;
print('${playing?.position} of ${playing?.duration}');
```

The server only passes the commands on, together with the token of your client, and each player decides which ones it follows. `players.send()` sends a command that has no method here. The [PlexPlayersApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexPlayersApi-class.html) reference lists the others.

## Play queues

A play queue is a list of tracks that lives on the server, together with the one that is playing now. You need one if the user can move playback to another Plex player, or add tracks from a second device. If your app only plays by itself, keep the queue in your app and skip this section.

### Creating a queue

```dart
final server = await plex.server.identity();

String tracks(List<String> ratingKeys) => PlexPlayQueuesApi.seedFromItems(
      machineIdentifier: server.machineIdentifier,
      ratingKeys: ratingKeys,
    );

final queue = await plex.playQueues.create(
  type: PlexMediaType.audio,
  uri: tracks(['12345', '12346', '12347']),
);
```

A queue refers to its tracks through a URI, and `seedFromItems` builds it for you. Keep `queue.id`, because every other call needs it. By default Plex may add more tracks after yours. Pass `continuous: false` if you do not want that. To play a playlist, pass its `playlistId` in place of the URI.

### Reading and changing it

```dart
final entries = await plex.playQueues.items(playQueueId: queue.id);

// Play this one next. Without playNext it goes to the end.
await plex.playQueues.addItems(
  playQueueId: queue.id,
  uri: tracks(['99999']),
  playNext: true,
);

await plex.playQueues.removeItem(
  playQueueId: queue.id,
  playQueueItemId: entries.last.playQueueItemId!,
);
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/next.svg" width="100%" alt="A play queue A to E where B is playing. addItems(uri: …) puts X at the end: A, B, C, D, E, X. With playNext: true X goes after the current one: A, B, X, C, D, E. Below, uri and playlistId, the two sources of the new items."></picture>

The same track can be in a queue twice. That is why you remove or move an entry by its `playQueueItemId`, and not by the `ratingKey` of the track.

When you play from a queue, add that id to your reports as `playQueueItemID`, so the server knows which entry is playing.

### Reading a long queue

`playQueues.get()` returns the queue with its state: `selectedItemId` is the entry that is playing and `totalCount` the number of entries. It is `null` when the server no longer has the queue. A long queue comes in part, with about 20 entries on each side of the current one. To read on, ask for those around the last entry you have:

```dart
final part = await plex.playQueues.get(playQueueId: queue.id);
if (part == null) return;

final next = await plex.playQueues.get(
  playQueueId: queue.id,
  center: part.items.last.playQueueItemId,
  window: 100,
);
```

The answer contains entries that you already have, so skip them by their `playQueueItemId`. Keep to steps of 100, because the server cuts larger ones short.

### Shuffling and clearing

`shuffle` mixes the queue and `unshuffle` brings back the original order. `reset` makes the first entry the current one again, and `clear` empties the queue without deleting it.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/queue.svg" width="100%" alt="A queue A to E with C current, and what six calls leave. moveItem() gives A, E, B, C, D, removeItem() A, C, D, E, shuffle() an example random order, unshuffle() the original one, reset() makes A current, clear() empties it and keeps the id."></picture>

The [PlexPlayQueuesApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexPlayQueuesApi-class.html) reference has the remaining options, such as adding a whole playlist or moving an entry.
