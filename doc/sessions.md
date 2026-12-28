The server knows what every user is playing, what they played before, and which players are open on its network. This page shows how to read all three, and how to turn your app into the remote control of another player.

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

## Reading the history

Every play that counted is in the history. These are the plays of the last month, the newest first:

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

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/remote.svg" width="100%" alt="Messages between your app, the server and a player. players.list() asks the server which players it sees. playMedia(), pause(), seekTo() and timeline() go to the server, which passes them on to the player and brings its answer back."></picture>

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

Each player decides which commands it follows. **The server gives it the token of your client too**, so control only the players of a network that you trust. If the player is closed in the meantime, the call throws an exception whose `isNotFound` is true.

`players.send()` sends a command that has no method here. The [PlexPlayersApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexPlayersApi-class.html) reference lists the others.

### Starting something on it

The player reads the item from the server by itself, so tell it which server, and at which address on your network. Many players also want a [play queue](https://pub.dev/documentation/dart_plex/latest/topics/Playback%20and%20play%20queues-topic.html):

```dart
final server = await plex.server.identity();
final queue = await plex.playQueues.create(
  type: PlexMediaType.audio,
  uri: PlexPlayQueuesApi.seedFromItems(
    machineIdentifier: server.machineIdentifier,
    ratingKeys: [track.ratingKey],
  ),
);

await plex.players.playMedia(
  playerId: player.id,
  key: '/library/metadata/${track.ratingKey}',
  containerKey: '/playQueues/${queue.id}',
  serverId: server.machineIdentifier,
  address: '192.168.1.10',
  token: await plex.server.transientToken(),
);
```

The `token` is what the player signs in with. `server.transientToken()` gives one that expires by itself, after 48 hours at most.
