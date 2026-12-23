Plex can receive television through a tuner, a device connected to an aerial or a cable, and record programmes to disk. The part of the server that does this is called the DVR. You need this page only if your app shows live channels or manages recordings, and the server needs a tuner.

This part of the package follows Plex's API documentation, but it has not been tested with a real tuner. Try it on your own server before you rely on it.

## Finding the channels

A server can have more than one DVR. Read the list, then ask for the channels of one:

```dart
final dvrs = await plex.liveTv.dvrs();
if (dvrs.isEmpty) return; // no television on this server

final dvr = dvrs.first;
final channels = await plex.liveTv.dvrChannels(dvrKey: dvr.key);
```

`dvr.key` is a path such as `/livetv/dvrs/28`. The calls in `plex.dvrs` want only the id, which is the last part of it:

```dart
final dvrId = dvr.key.split('/').last;
```

## Watching live

To start watching, ask the DVR to tune to a channel:

```dart
await plex.dvrs.tuneChannel(dvrId: dvrId, channel: '2.1');
```

The server then opens a live session. `sessions` lists all the open ones, as the programmes being watched:

```dart
for (final programme in await plex.liveTv.sessions()) {
  print(programme.title);
}
```

The player needs a URL, which `sessionPlaylistUrl` builds. It points to an HLS stream, a format that most players can open:

```dart
final url = plex.liveTv.sessionPlaylistUrl(
  sessionId: sessionId,
  consumerId: consumerId,
);
```

`sessionId` is the id of the live session, and `consumerId` that of the client connected to it. The package has no typed field for them. Set `PlexClient.keepRaw = true` before you call `sessions`, and look at the server's full answer in `raw`. The URL contains the user's token, so keep it out of logs.

## Recording a programme

A recording starts from a rule, which Plex calls a subscription: "record this episode", or "record the whole show". The server suggests the possible rules for a programme, so you can offer them to the user:

```dart
final options = await plex.subscriptions.template(guid: programme.guid!);

// When the user has picked one:
final rule = await plex.subscriptions.create(
  targetLibrarySectionID: option.targetLibrarySectionId!,
  type: option.type,
  prefs: {
    for (final setting in option.settings) '${setting['id']}': setting['value'],
  },
);
```

`targetLibrarySectionID` is the library where the recordings go. The settings come from the suggestion, and you can change them before you send them. `create` also accepts `hints` and `params`, two maps that describe the programme to the server. The suggestion may carry their values in `raw`, if `keepRaw` was on when you called `template`.

Afterwards, show the user what is going to be recorded:

```dart
for (final recording in await plex.subscriptions.scheduledRecordings()) {
  print('${recording.metadata?.title}: ${recording.status}');
}
```

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/record_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/record_light.svg" width="100%" alt="template() proposes the ways to record a program, create() makes the rule, or null when the answer holds none, scheduledRecordings() lists every recording planned. Below, the fields of PlexMediaGrabOperation and processAll(), reorder(), cancelGrab()."></picture>

### Changing and deleting rules

```dart
final rules = await plex.subscriptions.list(includeGrabs: true);

for (final rule in rules) {
  print('${rule.title}: ${rule.grabs.length} recordings');
}

await plex.subscriptions.delete(
  subscriptionId: rules.first.key!.split('/').last,
);
```

`grabs` holds the recordings of the rule that are planned or in progress. Deleting a rule does not delete what it has already recorded.

When two programmes overlap and there is only one tuner, the order of the rules decides which one is recorded. `reorder` changes it. To stop a recording that is running, pass its id to `cancelGrab`.

## Setting up a tuner

Most owners do this once, in Plex's own app. If yours has to do it, the calls need an administrator's token:

```dart
final found = await plex.devices.discover();

final id = found.firstOrNull?.id;
if (id != null) {
  await plex.devices.startScan(deviceId: '$id', source: 'antenna');
}
```

`discover` looks for tuners on the server's network, and the scan finds the channels that one can receive. A device that does not show up can be added by its address with `add`.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/tuner_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/tuner_light.svg" width="100%" alt="Two columns. Once, by the owner of the server: devices.discover(), devices.add() with an hdhomerun address or an M3U url, devices.startScan(). Each time: dvrs.tuneChannel(), liveTv.sessions(), and sessionPlaylistUrl(), the index.m3u8 for your player."></picture>

The programme guide is set up with `plex.epg`. It finds the lineups, which are the lists of channels offered in a country or a region, and `plex.dvrs.addLineup` connects one to the DVR. See the [PlexDevicesApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexDevicesApi-class.html), [PlexEpgApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexEpgApi-class.html) and [PlexDvrsApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexDvrsApi-class.html) references for the details.
