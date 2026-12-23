`plex.playlists` reads and changes the playlists of the user who is signed in. This page shows how to list them, play one, create and edit them, and import playlist files. A playlist is a `PlexMetadata` like the items of the library, so it has a `title`, and its `ratingKey` is the `playlistId` that the calls here ask for.

## Listing playlists

```dart
final playlists = await plex.playlists.list(
  type: PlexMediaType.audio,
  sort: PlexSort.titleSort,
  size: 100,
);
```

The type can also be `video` or `photo`. Without it you get all three. The list has at most 50 playlists unless you ask for more, and `start` reads the next page.

If the user has many, let the server search by title:

```dart
final mixes = await plex.playlists.list(
  type: PlexMediaType.audio,
  filters: [PlexFilter.titleContains('mix')],
);
```

The filters are the same as for the [library](https://pub.dev/documentation/dart_plex/latest/topics/Library-topic.html). `count` takes them too, and returns only the number.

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

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/seed_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/seed_light.svg" width="100%" alt="The server:// uri built from machineIdentifier and the rating keys 541 and 547. Below, three calls: create() posts a new regular playlist, addItems() puts items at the end, upload() makes playlists from m3u files on the server."></picture>

## Adding, removing and moving tracks

New tracks always go at the end:

```dart
await plex.playlists.addItems(
  playlistId: playlist.ratingKey,
  machineIdentifier: server.machineIdentifier,
  itemRatingKeys: [track.ratingKey],
);
```

The same track can be in a playlist twice. For this reason each entry has an id of its own, `playlistItemId`, and you use that to remove or move it:

```dart
final entries = await plex.playlists.items(playlistId: playlist.ratingKey);

await plex.playlists.removeItem(
  playlistId: playlist.ratingKey,
  playlistItemId: entries.first.playlistItemId!,
);
```

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/entries_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/entries_light.svg" width="100%" alt="playlists.items() with four entries, ids 11 to 14. Entries 11 and 13 are the same track, Probe Song, ratingKey 541. removeItem() with playlistItemId 13 takes away only that entry, and the other one stays."></picture>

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

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/move_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/move_light.svg" width="100%" alt="Two moves of entry 14, D, in the list A, B, C, D. With afterPlaylistItemId 11 the order becomes A, D, B, C. Without afterPlaylistItemId the entry goes to the start: D, A, B, C. Before and after are side by side."></picture>

## Renaming and deleting

```dart
await plex.playlists.rename(playlistId: playlist.ratingKey, title: 'New name');
await plex.playlists.delete(playlistId: playlist.ratingKey);
```

## Smart playlists

A smart playlist has no fixed list of tracks. It has a rule, such as "added in the last month", and the server works out the content. You read and play it like any other, but you cannot add, remove or move its tracks.

Ask for one kind at a time if your app treats them differently, for example to show the playlists that a track can be added to:

```dart
final editable = await plex.playlists.list(
  type: PlexMediaType.audio,
  smart: false,
);
```

If you want to show the rule itself, `generators` returns it.

## Importing playlist files

The server can turn `.m3u` files into playlists. The path is on the server's disk, not on the device where your app runs, and can be one file or a folder:

```dart
final imported = await plex.playlists.upload(path: '/srv/music/playlists');
```

If you import the same path again, the new playlist replaces the old one. Pass `force: false` to keep both: the new one then has the date and time in its name.
