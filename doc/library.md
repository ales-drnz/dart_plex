Most of what a music or video app shows comes from `plex.library`. This page starts with the lists every app has, artists, albums and tracks, and then covers filters, similar music, collections and editing. It assumes a client that is already connected to a server.

## Choosing a library

A Plex server keeps its content in libraries, which the API calls sections. Ask for them first, because almost every other call needs the id of one:

```dart
final sections = await plex.library.sections();

final musicLibraries = [
  for (final section in sections)
    if (section.isMusic) section,
];
```

For the other types there are `isMovies`, `isTvShows` and `isPhotos`. A server can have several libraries of the same type, or none, so let the user choose when there is more than one. In the examples below, `music` is the library they chose.

## Listing albums, artists and tracks

`allByType` lists one kind of item in a library, a page at a time. For a list that grows as the user scrolls, ignore the calls that come while a page is loading, or you will add the same page twice:

```dart
final albums = <PlexMetadata>[];
var hasMore = true;
var loading = false;

Future<void> loadMore() async {
  if (loading || !hasMore) return;
  loading = true;
  try {
    final page = await plex.library.allByType(
      sectionId: music.id,
      type: PlexMetadataType.album,
      start: albums.length,
      size: 100,
      sort: PlexSort.titleSort,
    );
    albums.addAll(page.items);
    hasMore = albums.length < page.totalSize;
  } finally {
    loading = false;
  }
}
```

For the other lists of the app, change the type to `PlexMetadataType.artist` or `PlexMetadataType.track`. A page has 50 items if you do not give a size. Do not ask for more than 1,000, which Plex plans to refuse. `totalSize` tells you how many there are in all.

If you only want the number, for example to show "1,204 albums", use `countByType`. It takes the same type and filters, and does not download the items.

### What an item contains

Every item is a `PlexMetadata`, whatever its type. Its `ratingKey` is the id that other calls ask for. The names of the album and the artist are in the fields for the parent and the grandparent:

| | Artist | Album | Track |
| :--- | :--- | :--- | :--- |
| `title` | The artist | The album | The track |
| `parentTitle` | | The artist | The album |
| `grandparentTitle` | | | The artist |

The ids follow the same pattern, so `track.parentRatingKey` opens the album of a track. Shows work in the same way, with seasons in place of albums and episodes in place of tracks. For the picture in `thumb`, see [Images and hubs](https://pub.dev/documentation/dart_plex/latest/topics/Images%20and%20hubs-topic.html).

### Sorting

`PlexSort` has a constant for each common order. Add `.desc` to reverse it, and `then` to say what happens when two items are equal:

```dart
final newestFirst = PlexSort.year.desc.then(PlexSort.titleSort);
final mostPlayed = PlexSort.viewCount.desc;
final shuffled = PlexSort.random;
```

`PlexSort.random` makes a new order for each request, so two pages of it can repeat an item or miss one. To page through a shuffled list, use a [play queue](https://pub.dev/documentation/dart_plex/latest/topics/Playback%20and%20play%20queues-topic.html).

### Recently added

```dart
final recent = await plex.library.recentlyAdded(sectionId: music.id, size: 20);
```

The newest items come first. In a music library you always get albums, not single tracks. Leave out `sectionId` to look at the whole server.

### Jumping to a letter

For a long list, `firstCharacters` returns the letters that the titles start with. When the user taps one, load the items under it:

```dart
final letters = await plex.library.firstCharacters(
  sectionId: music.id,
  type: PlexMetadataType.album,
);

final page = await plex.library.allByType(
  sectionId: music.id,
  type: PlexMetadataType.album,
  filters: [PlexFilter.firstCharacter(letters.first.title)],
);
```

## Opening an artist or an album

The library is a tree, and `children` goes down one level. For an artist it returns the albums, for an album the tracks:

```dart
final artistAlbums = await plex.library.children(
  ratingKey: artist.ratingKey,
  sort: PlexSort.year.desc,
);

final tracks = await plex.library.children(ratingKey: album.ratingKey);
```

For a "play all" button on an artist, `grandchildren` returns all their tracks with a single request. `allLeaves` goes to the bottom of the tree from any level, so it also gives you every episode of a show.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/tree.svg" width="100%" alt="An example tree: one artist, 3 albums, 12 tracks in groups of 4, 3 and 5. children() returns the 3 albums, grandchildren() the 12 tracks in album order, allLeaves() the 12 tracks in library order. Only children() takes sort."></picture>

These calls return the whole list. An artist can have thousands of tracks, so pass `size` and `start` to read a page. To go through all the pages in a loop, use `PlexPaging`, described in [Errors and paging](https://pub.dev/documentation/dart_plex/latest/topics/Errors%20and%20paging-topic.html).

## Reading one item in full

Lists leave out some details to stay small. When the user opens an item, or when you need its audio streams, lyrics or loudness, ask for that item alone:

```dart
try {
  final full = await plex.library.item(ratingKey: track.ratingKey);
  if (full == null) {
    removeFromScreen(track); // it was deleted from the server
  } else {
    showDetails(full);
  }
} on PlexException {
  showError('The details cannot be read');
}
```

`full.media` lists the versions of the item, with codec, bitrate and sample rate. Each version has one or more `parts`, which are the files, and each part has its `streams`. `full.audioStream` is a shortcut to the audio stream that is selected. [Streaming](https://pub.dev/documentation/dart_plex/latest/topics/Streaming-topic.html) shows how to play an item, and the [PlexMetadata](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexMetadata-class.html) reference lists every field.

For a whole queue that your app has saved, `library.items()` reads any number of items and keeps your order:

```dart
final queue = await plex.library.items(ratingKeys: savedKeys);
```

An item that is gone is left out, so the answer can be shorter than your list.

### Asking for more than the details

`PlexItemOptions` adds what else a page needs to the same request, such as the extras of a film and the items like it. It can also have the server check that the file is still on the disk:

```dart
final film = await plex.library.item(
  ratingKey: movie.ratingKey,
  options: const PlexItemOptions(
    includeExtras: true,
    includeRelated: true,
    checkFiles: true,
  ),
);

final trailers = film?.extras ?? const [];
final missing = film?.media.any((m) => m.parts.any((p) => p.exists == false));
```

Without the option, `exists` is `null`: the server has not looked. The [PlexItemOptions](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexItemOptions-class.html) reference has the whole list.

### Intros, credits and chapters

For movies and episodes, the server can tell you where the intro and the credits are, so that you can offer to skip them. It sends this only when you ask:

```dart
final full = await plex.library.item(
  ratingKey: episode.ratingKey,
  includeMarkers: true,
  includeChapters: true,
);

final intro = full?.markersOf(PlexMarkerType.intro).firstOrNull;
if (intro != null) showSkipButton(from: intro.start, to: intro.end);
```

The chapters are in `full.chapters`, each with a title, a start and an end.

## Filtering a list

Pass `filters` to `allByType` or `countByType` and the server returns only the items that match all of them:

```dart
final page = await plex.library.allByType(
  sectionId: music.id,
  type: PlexMetadataType.album,
  filters: [PlexFilter.yearAfter(2009), PlexFilter.unplayed()],
  sort: PlexSort.year.desc.then(PlexSort.titleSort),
);
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/query.svg" width="100%" alt="Three PlexFilter objects become genre=6,8 and year&gt;&gt;=2009 and unwatched=1. Below, the request of library.allByType() line by line: type 9 for albums, start 0 and size 50, the sort by year descending then titleSort, and the three filters."></picture>

There are ready-made filters for the title, the year, the user's rating and what has been played, and more for movies, such as resolution, HDR and languages. The [PlexFilter](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexFilter-class.html) reference has them all.

An item has to match every filter, even when two are on the same field. To match any of several values, put them in one filter:

```dart
final jazzOrBlues = [PlexFilter.tag('genre', [6, 8])];
final jazzAndBlues = [
  PlexFilter.tag('genre', [6]),
  PlexFilter.tag('genre', [8]),
];
```

### Filtering by genre, mood or style

Plex filters these by a number, not by name. `genres` gives you the list to show, and `PlexFilter.of` turns the user's choice into a filter:

```dart
final genres = await plex.library.genres(
  sectionId: music.id,
  type: PlexMetadataType.album,
);

// When the user picks one:
final page = await plex.library.allByType(
  sectionId: music.id,
  type: PlexMetadataType.album,
  filters: [PlexFilter.of(genre)],
);
```

For moods, styles and the rest, ask the library which filters it has. You can build a whole filter menu this way:

```dart
final facets = await plex.library.filters(sectionId: music.id);
final mood = facets.where((f) => f.field == 'mood').firstOrNull;

if (mood != null) {
  final moods = await plex.library.filterValues(
    filter: mood,
    type: PlexMetadataType.track,
  );
}
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/facets.svg" width="100%" alt="Four steps from top to bottom. filters() gives the facet genre, filterValues() gives its tags, such as id 6, Jazz, PlexFilter.of() turns the tag into a filter with field genre and value 6, and allByType() returns the albums with it."></picture>

Some filters, such as `unwatched`, are only on or off. They have no values to list, and `filterValues` throws for them.

### Codecs and languages

These lists come from the files themselves, and take filters of their own. Here, the languages one can hear in the films of the nineties:

```dart
final languages = await plex.library.audioLanguages(
  sectionId: movies.id,
  type: PlexMetadataType.movie,
  filters: [PlexFilter.yearAfter(1989), PlexFilter.yearBefore(2000)],
);
```

`videoCodecs`, `audioCodecs`, `audioLayouts`, `subtitleCodecs` and `subtitleLanguages` work in the same way.

### Filtering by any other field

If no ready-made filter fits, build one from the field, the operator and the value:

```dart
final popular = PlexFilter.number(
  'viewCount',
  10,
  operator: PlexFilterOperator.greaterThan,
);
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/ops.svg" width="100%" alt="A table of PlexFilterOperator with the Dart call and the query it makes: matches genre=6, doesNotMatch genre!=6, greaterThan year&gt;&gt;=2009, lessThan year&lt;&lt;=2000, isExactly title==Abbey Road, isNotExactly title!==Live."></picture>

Check the name of the field against the list from `filters`. The server ignores a name it does not know, and then you get the whole library back with no error.

## Similar music and radio

`similar` suggests items like the one you give it, for a "you may also like" row. It works with albums, artists, movies and shows:

```dart
final picks = await plex.library.similar(ratingKey: album.ratingKey, count: 12);
```

Plex can also compare how tracks sound. With this sonic analysis you can build a radio that starts from a track:

```dart
final radio = await plex.library.nearestToTrack(
  ratingKey: track.ratingKey,
  limit: 25,
  maxDistance: 0.25,
  excludeParentRatingKey: track.parentRatingKey,
);
```

The last argument leaves out the album of the track, and there is a similar one for the artist. A lower `maxDistance` gives fewer tracks, closer to the first. `sonicPath` does something different: it finds the tracks that lead gradually from one song to another.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/sonic.svg" width="100%" alt="A scale of sonic distance from 0 to 0.3 with the track at 0. Five example tracks from 0.03 to 0.21 are inside maxDistance 0.25, one at 0.27 is left out. Below, sonicPath() returns the tracks between startId and endId."></picture>

The sonic analysis needs a Plex Pass, the paid Plex subscription, on the account that owns the server. Tracks that the server has not analysed yet cannot be used for this, so be ready for an empty list.

## Collections

A collection is a group of items that somebody put together, such as "Road trip" or a series of films. List the ones in a library, then open one:

```dart
final collections = await plex.library.sectionCollections(sectionId: music.id);

final items = await plex.collections.items(
  collectionId: collections.first.ratingKey,
);
```

To create one, tell the server what goes in it. `seedFromItems` builds the URI of the items from their ids:

```dart
final server = await plex.server.identity();

final collection = await plex.collections.create(
  sectionId: music.id,
  title: 'Road trip',
  type: PlexMetadataType.album,
  seedUri: PlexPlayQueuesApi.seedFromItems(
    machineIdentifier: server.machineIdentifier,
    ratingKeys: ['12345', '12346'],
  ),
);
```

`addItems`, `removeItem` and `moveItem` change it later. To delete the collection, call `plex.collections.delete` with its `ratingKey`. The items in it stay in the library.

## Editing and maintenance

These calls change the library for everyone, so they need the token of an administrator. The most common ones correct a title and look for new files:

```dart
await plex.library.editItem(
  ids: album.ratingKey,
  type: PlexMetadataType.album,
  args: {'title.value': 'New title', 'title.locked': 1},
);

await plex.library.refreshSection(sectionId: music.id);
```

Locking a field keeps your value when the server next updates its information from the internet. Without the lock it may be replaced.

To change the genres and other tags, or several items at once, use `updateSectionItems` with `PlexItemChanges`, which writes the names that the server reads:

```dart
await plex.library.updateSectionItems(
  sectionId: music.id,
  type: PlexMetadataType.album.value,
  ratingKeys: [album.ratingKey],
  changes: const PlexItemChanges(
    addTags: {
      'genre': ['Ambient'],
    },
    removeTags: {
      'genre': ['Rock'],
    },
    lock: {'genre'},
  ).toArgs(),
);
```

Choose the items with `ratingKeys` or with `filters`. **With neither, the change goes to every item of that type in the library.** The server also ignores a filter on a field that it does not know, and then changes everything, so try a filter of your own with `countByType` first. `editItem` treats tags in another way: the ones that you send take the place of all the others.

If you give several albums of one artist the same `title`, the server can merge them into one.

Be careful with `deleteMetadataItem`. It deletes the media files too, not only the entry in the library.

The [PlexLibraryApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexLibraryApi-class.html) reference has the rest: matching and merging items, detecting intros, creating libraries, emptying the trash, browsing by folder.

## Making long track lists lighter

Each track in a list carries the details of its file. If a screen only shows titles, you can leave them out and save about a fifth of the download:

```dart
final rows = await plex.library.children(
  ratingKey: album.ratingKey,
  excludeElements: ['Media'],
);
```

You cannot build a stream URL from these rows. Read the track again with `item` before playing it. The option is useful for tracks, episodes and movies only, because albums and artists have no files of their own.
