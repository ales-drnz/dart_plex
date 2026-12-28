A Plex server can tell your app when something happens, so you do not have to keep asking: a track was added, a scan has finished, somebody pressed pause. The first half of this page shows how to follow these events. The second half is about downloading files to the device.

## Following what happens on the server

```dart
final events = plex.notifications.connectEventSource().events();

final subscription = events.listen(
  (event) {
    switch (event) {
      case PlexLibraryItemEvent(isDeleted: true):
        library.remove(event.itemId);
      case PlexLibraryItemEvent(isReady: true):
        refresh(event.itemId); // see below
      case PlexPlaySessionEvent():
        nowPlaying.update(event.ratingKey, event.state);
      case PlexActivityEvent(isLibraryScan: true):
        showScan(event.isEnded ? null : event.progress);
      case _: // everything else
    }
  },
  onError: (Object e) => log('$e'),
);
```

The connection opens when you start listening. If it cannot open, the error arrives in `onError` and the stream ends. When you no longer need the events, `subscription.cancel()` closes the connection.

`events()` turns the messages of the server into classes, so you can choose the ones you care about with a `switch`:

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/classes.svg" width="100%" alt="The type of a notification frame on the left, its class on the right: playing is PlexPlaySessionEvent, timeline PlexLibraryItemEvent, activity PlexActivityEvent, status PlexStatusEvent, anything else PlexUnknownEvent. Each has its main fields."></picture>

### Knowing when an item is ready

A new track does not arrive in one event. The server creates it first and fills in the details afterwards, and it sends an event at each step. Wait for `isReady` before you read the item, or you will show a track without a title.

Do not read an item at every event. The first scan of 15,000 tracks sent 190,000 of them, and an item can become ready more than once. Collect the ids, and read them together when the server has been quiet for a moment:

```dart
final changed = <String>{};
Timer? quiet;

Future<void> readChanged() async {
  final ids = changed.toList();
  changed.clear();
  try {
    library.update(await plex.library.items(ratingKeys: ids));
  } on PlexException {
    changed.addAll(ids); // for the next time
  }
}

void refresh(String itemId) {
  changed.add(itemId);
  quiet?.cancel();
  quiet = Timer(const Duration(seconds: 3), readChanged);
}
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/item.svg" width="100%" alt="The numbers of PlexLibraryItemEvent.state. A new track goes from 0, isCreated, through 1 and 4, loading, to 5, isReady, when it is time to read it again. 9 is isDeleted and comes once. New artwork comes as state 5 again with a newer updatedAt."></picture>

### Staying connected

The stream does not reconnect. When the server restarts or the network drops, it ends, and it is up to you to open it again. An app that follows events all the time needs a loop:

```dart
bool following = true;

Future<void> follow() async {
  while (following) {
    try {
      final events = plex.notifications.connectEventSource().events();
      unawaited(library.reloadAll()); // no await, so that listening starts at once
      await for (final event in events) {
        handle(event);
      }
    } on PlexException catch (e) {
      // The token was refused, or the certificate is not trusted.
      if (e.isCertificateError || !e.isTransient) rethrow;
    }
    await Future<void>.delayed(const Duration(seconds: 5));
  }
}

Future<void> stopFollowing() async {
  following = false;
  await plex.notifications.closeEventSource();
}
```

Whatever happened while you were disconnected is not sent again. That is why the loop also reads the library again each time it connects. `reloadAll` stands for your own code, and should handle its own errors.

### Using a WebSocket

The server sends the same events over a WebSocket too. The difference is what happens when the connection dies without notice, as it does when a laptop sleeps or a phone changes network. The event source hears from the server every few seconds and notices the silence. A WebSocket can stay open and mute for a long time.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/sockets.svg" width="100%" alt="connectWebSocket() and connectEventSource() compared by opening, token and dead link. Below, the seconds of silence of an EventSource: a ping at 10 s brings them to 0, then the link dies, and at 40 s, after 30 s of silence, it ends with a timeout."></picture>

If a WebSocket suits you better, only the first line changes. The connection is open when `connectWebSocket` returns, and a failure to open is thrown there:

```dart
final frames = await plex.notifications.connectWebSocket();
final subscription = frames.events().listen(handle);
```

When the stream ended on its own, `plex.notifications.webSocketCloseCode` and `webSocketCloseReason` say why, if the server gave a reason. The code is `1006` when the connection dropped without one.

Both methods accept a `filter`, such as `'playing'`, to receive one kind of event only. The [PlexNotificationsApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexNotificationsApi-class.html) reference has the remaining options.

## Downloading a file

`downloadToFile` saves a file from the server to the device. It lives in a separate library, because it needs `dart:io` and so does not work in a browser:

```dart
import 'package:dart_plex/dart_plex.dart';
import 'package:dart_plex/io.dart';

Future<String> download(PlexMetadata track) async {
  final (url, extension) = plex.streaming.directFileUrl(
    partKey: track.media.first.parts.first.key!,
  );
  final path = '${musicFolder.path}/${track.ratingKey}.$extension';

  await plex.downloadToFile(
    url,
    path,
    progressInterval: const Duration(milliseconds: 200),
    onProgress: (received, total) {
      if (total != null) showProgress(received / total);
    },
  );
  return path;
}
```

The file goes to a temporary name first and gets its real one when it is complete, so you never find half a track at `path`. If the download fails, `downloadToFile` throws a `PlexException` and removes what it had written.

`onProgress` is called for every piece that arrives, which can be many times a second. `progressInterval` keeps it to a pace that suits a progress bar.

An MP3 arrives without its tags and cover, because the server removes them. Take the title and the artwork from the server, as [Streaming](https://pub.dev/documentation/dart_plex/latest/topics/Streaming-topic.html) explains.

### Continuing a download that stopped

For large files, pass `resume: true`. What has already arrived is then kept when the connection drops, and the next call with the same path goes on from there:

```dart
final pauseToken = PlexCancelToken();

await plex.downloadToFile(
  url,
  path,
  resume: true,
  cancelToken: pauseToken,
);
```

This also gives you a pause button. `pauseToken.cancel()` stops the download, which throws an error with `isCancelled`, and calling `downloadToFile` again continues it.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/resume.svg" width="100%" alt="A 100 MB download that drops at 62 MB. The first call leaves song.flac.part, the next one keeps it and asks for bytes=62000000-. A 206 adds the rest, a 200 or another version starts again, a 416 deletes the part and starts again, others throw."></picture>

Run one download at a time for each path. If the user gives up on a paused download, delete the two files next to it, whose names end in `.part` and `.part.validator`.

### Letting the server prepare the file

`directFileUrl` gives you the file as it is on the server. Plex also has download queues, in which the server first converts a file into a format that suits the device. This is an older part of Plex, made for its own mobile apps, and most apps do not need it.

```dart
final queue = await plex.downloadQueue.create();
await plex.downloadQueue.add(
  queueId: queue.id,
  keys: ['/library/metadata/${movie.ratingKey}'],
  options: const PlexTranscodeOptions(videoResolution: '1280x720'),
);

// Later, when you check on the queue:
for (final item in await plex.downloadQueue.items(queueId: queue.id)) {
  if (item.status == 'error') showError('The server could not prepare it');
  if (item.status != 'available') continue;
  await plex.downloadToFile(
    plex.downloadQueue.itemMediaUrl(queueId: queue.id, itemId: item.id),
    '${movieFolder.path}/${item.key}.mp4', // with the extension that fits
  );
}
```

The server has to know what your player opens. Say it in the `clientProfileExtra` of `PlexCredentials`, or every item ends as `error`. On macOS, Linux and the web also pass `clientProfileName: 'Generic'` to `add`, because the server has no profile for them.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/dqueue.svg" width="100%" alt="The states of an entry in the download queue: deciding, waiting, processing, available. Below, the calls with their endpoints: create(), add(), items(), restart() and remove(), and itemMediaUrl(), which gives the file once it is available."></picture>
