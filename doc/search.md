This page shows how to add a search box to your app, with results that update while the user types, and which of the four search calls to use for other screens.

## Searching everything

`search.hubs` is the call for a general search page. It returns the results in groups, one for each kind: artists, albums, tracks and so on. Each group is a `PlexHub`, with a title you can show and a list of items.

```dart
final hubs = await plex.search.hubs(
  query: 'pink floyd',
  sectionId: music.id,
);

for (final hub in hubs) {
  if (hub.items.isEmpty) continue;
  print(hub.title);
  for (final item in hub.items) {
    print('  ${item.title}');
  }
}
```

The server also sends the groups in which it found nothing, so skip the empty ones. `sectionId` limits the search to one library. Leave it out to search the whole server.

A group has up to 10 results. Raise `limit` if you want more.

## Searching while the user types

Every key starts a new search, and the answer to an old one can arrive after the answer to a new one. Cancel the old request each time, so that it can never replace the right results:

```dart
PlexCancelToken? current;

Future<void> onQueryChanged(String text) async {
  current?.cancel();
  if (text.trim().isEmpty) {
    showResults([]);
    return;
  }

  final token = current = PlexCancelToken();
  try {
    final hubs = await plex
        .withCancelToken(token)
        .search
        .hubs(query: text, sectionId: music.id);
    showResults(hubs);
  } on PlexException catch (e) {
    if (!e.isCancelled) showError(e.message);
  }
}
```

A cancelled search throws, and `isCancelled` tells it apart from a real failure. A token works only once, which is why each search creates a new one.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/typing_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/typing_light.svg" width="100%" alt="A time axis from 0 to 800 ms. The keys d, a, f, t come at 0, 140, 300 and 420 ms. Each key cancels the search of the one before, and only the search for daft, from 420 to 700 ms, returns its List of PlexHub."></picture>

## Choosing another kind of search

Sometimes groups are not what you need. For a screen that shows only tracks, or a "see all albums" page, search one library for one type:

```dart
final tracks = await plex.search.section(
  sectionId: music.id,
  query: 'money',
  type: PlexMetadataType.track,
  limit: 50,
);
```

For a voice assistant, `search.voice` takes a sentence as the user said it. It is slow, so give it a type whenever you can:

```dart
final spoken = await plex.search.voice(
  query: 'play something by pink floyd',
  type: PlexMetadataType.track,
);
```

The fourth call, `search.flat`, is an older one that mixes every kind of item in a single list. Use it if you want to group the results yourself.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/search_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/search_light.svg" width="100%" alt="Four search calls with endpoint and limit. hubs() and voice() answer with one group for each kind, 10 items a group by default. section() gives one list of a required type, flat() one list of every kind, 30 items by default."></picture>

If you already have a list on screen and only want to narrow it by title, you do not need a search. Add `PlexFilter.titleContains` to the list, as shown in [Library](https://pub.dev/documentation/dart_plex/latest/topics/Library-topic.html).
