`plex.playlists` reads and changes the playlists of the user who is signed in. This page shows how to list them, play one, create and edit them, and import playlist files. A playlist is a `PlexMetadata` like the items of the library, so it has a `title`, and its `ratingKey` is the `playlistId` that the calls here ask for.

## Listing playlists

```dart
final playlists = await plex.playlists.list(
  type: PlexMediaType.audio,
  sort: PlexSort.titleSort,
  size: 100,
);
```

The type can also be `video` or `photo`. Without it you get all three. The list has at most 50 playlists unless you ask for more, and `start` reads the next page. `playlists.count()` tells you how many there are in all.

If the user has many, let the server search by title:

```dart
final mixes = await plex.playlists.list(
  type: PlexMediaType.audio,
  filters: [PlexFilter.titleContains('mix')],
);
```

The filters are the same as for the [library](https://pub.dev/documentation/dart_plex/latest/topics/Library-topic.html). `count` takes them too.

### Showing the cover

A playlist usually has no `thumb`. Its cover is in `composite`, a picture that the server makes from the covers of its tracks:

```dart
final path = playlist.composite;
final cover = path == null
    ? null
    : plex.images.transcodeUrl(sourcePath: path, width: 300, height: 300);
```

## Reading the tracks

```dart
final entries = await plex.playlists.items(playlistId: playlist.ratingKey);
```

This returns the whole playlist. For a long one, pass `size` and `start` to read a page. The entries are normal tracks, ready to play as shown in [Streaming](https://pub.dev/documentation/dart_plex/latest/topics/Streaming-topic.html).

## Creating a playlist

```dart
final server = await plex.server.identity();

final playlist = await plex.playlists.create(
  title: 'My mix',
  type: PlexMediaType.audio,
  machineIdentifier: server.machineIdentifier,
  itemRatingKeys: ['12345', '12346', '12347'],
);
```

A playlist refers to its tracks through an address that contains the identifier of the server. The package builds it for you, but you have to pass the identifier. It does not change, so read it once and keep it. Leave out `itemRatingKeys` to start with an empty playlist.

The list can be as long as you like. Up to 2,000 tracks go in one request, and a longer list goes in several, in order. If one of these fails, the playlist is already on the server with the tracks sent before it.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/seed.svg" width="100%" alt="The server:// uri built from machineIdentifier and the rating keys 541 and 547. Below, three calls: create() posts a new regular playlist, addItems() puts items at the end, upload() makes playlists from m3u files on the server."></picture>

## Adding, removing and moving tracks

New tracks always go at the end:

```dart
await plex.playlists.addItems(
  playlistId: playlist.ratingKey,
  machineIdentifier: server.machineIdentifier,
  itemRatingKeys: [track.ratingKey],
);
```

A playlist holds a track only once. The server leaves out one that is already there, and gives no error. To tell the user, compare `leafCount` before and after.

Each entry has an id of its own, `playlistItemId`, and you use that to remove or move it:

```dart
final entries = await plex.playlists.items(playlistId: playlist.ratingKey);

await plex.playlists.removeItem(
  playlistId: playlist.ratingKey,
  playlistItemId: entries.first.playlistItemId!,
);
```

Only entries that you read with `playlists.items` have this id. A track that comes from the library or from a search does not, and neither do the entries of a smart playlist.

To move an entry, say which one it should follow. If you do not, it goes to the start:

```dart
await plex.playlists.moveItem(
  playlistId: playlist.ratingKey,
  playlistItemId: moved.playlistItemId!,
  afterPlaylistItemId: previous?.playlistItemId,
);
```

Here `moved` is the entry that the user dragged, and `previous` is the one now above it, or `null` at the top of the list.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/move.svg" width="100%" alt="Two moves of entry 14, D, in the list A, B, C, D. With afterPlaylistItemId 11 the order becomes A, D, B, C. Without afterPlaylistItemId the entry goes to the start: D, A, B, C. Before and after are side by side."></picture>

### From a play queue

`createFromPlayQueue` saves the queue that is playing as a new playlist, and `addPlayQueue` adds it to one that exists. `clear` removes every track and keeps the playlist.

## Renaming and deleting

```dart
await plex.playlists.rename(playlistId: playlist.ratingKey, title: 'New name');
await plex.playlists.delete(playlistId: playlist.ratingKey);
```

## Smart playlists

A smart playlist has no fixed list of tracks. It has a rule, such as "added in the last month", and the server works out the content. You read and play it like any other, but you cannot add, remove or move its tracks. `playlist.smart` tells you which kind you have.

Ask for one kind at a time if your app treats them differently, for example to show the playlists that a track can be added to:

```dart
final editable = await plex.playlists.list(
  type: PlexMediaType.audio,
  smart: false,
);
```

To make one, describe the search. `searchUri` takes the same filters and sorting as `allByType`:

```dart
final server = await plex.server.identity();

final favourites = await plex.playlists.createSmart(
  title: 'Best of 2009',
  type: PlexMediaType.audio,
  uri: PlexPlaylistsApi.searchUri(
    machineIdentifier: server.machineIdentifier,
    sectionId: music.id,
    type: PlexMetadataType.track,
    filters: [PlexFilter.year(2009), PlexFilter.ratingAbove(7)],
    sort: PlexSort.titleSort,
    limit: 100,
  ),
);
```

`updateSmart` gives it another rule, and `generators` returns the one it has.

## Importing playlist files

The server can turn `.m3u` files into playlists. The path is on the server's disk, not on the device where your app runs, and can be one file or a folder:

```dart
await plex.playlists.upload(
  path: '/srv/music/playlists',
  sectionId: music.id,
);
final playlists = await plex.playlists.list();
```

`sectionId` is the library that the tracks are in, and the server refuses the call without it. It does not say what it imported, and gives no error for a path that does not exist, so read the list again.

If you import the same path again, the new playlist replaces the old one. Pass `force: false` to keep both, which then have the same name.
