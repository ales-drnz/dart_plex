This page covers what you need to build a home screen: covers in the right size, backgrounds that match them, and the rows that Plex calls hubs, such as "Recently added" and "Continue listening".

## Showing a cover

An item has the path of its cover in `thumb`. The original can be several megabytes, so ask the server for a copy in the size you need:

```dart
final path = album.thumb;

final url = path == null
    ? null // show a placeholder
    : plex.images.transcodeUrl(
        sourcePath: path,
        width: 300,
        height: 300,
        format: PlexImageFormat.webp,
      );
```

You can give the URL to any image widget. The size is in real pixels, so multiply the size of the widget by the pixel ratio of the screen. Without `format` the server sends a JPEG. WebP is much smaller, so use it if your platform can show it.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/webp_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/webp_light.svg" width="100%" alt="Two bars in bytes for the same cover: 12 005 as JPEG, when no format is given, and 2 234 with PlexImageFormat.webp. Below, the defaults of transcodeUrl(), 500 by 500, upscale false and minSize 1, and the version inside the thumb path."></picture>

The URL contains the user's token. Do not write it to logs.

If you want the image itself and not a URL, for example to save it or to show it in a notification, use `fetch`:

```dart
final bytes = await plex.images.fetch(sourcePath: path, width: 600, height: 600);
```

It returns `null` when the server has no such image, and throws if the request fails. This way you know when it is worth trying again.

### Keeping covers in a cache

Do not use the URL as the key of a cache, because it changes with the token and with the address of the server. Use the id of the item with the version of its cover:

```dart
final cacheKey = '${album.ratingKey}@${album.thumbVersion}';
```

The version changes when somebody replaces the cover, so your app downloads the new one and keeps all the others. Add the size to the key if you load more than one. There are similar getters for the covers of the album and the artist of a track, `parentThumbVersion` and `grandparentThumbVersion`.

### Other pictures

Many items also have a wide background in `art`. Some have a square one in `squareArt`, and a `logo`, which is the title drawn on a transparent background. All of them can be `null`, and you load them in the same way as a cover.

For a blurred, rotated or tinted image, use [plex.transcoder.imageUrl](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexTranscoderApi/imageUrl.html), which has the complete set of options.

## Backgrounds from the colours of a cover

Plex can pick four colours from a cover, one for each corner, and blend them into a soft background. It looks good behind a player, and is called UltraBlur:

```dart
final palettes = await plex.ultraBlur.colors(sourceUrl: album.thumb!);
final colors = palettes.firstOrNull;

if (colors != null) {
  final background = plex.ultraBlur.imageUrl(
    topLeft: colors.topLeft,
    topRight: colors.topRight,
    bottomLeft: colors.bottomLeft,
    bottomRight: colors.bottomRight,
    width: 1920,
    height: 1080,
    noise: 1,
  );
}
```

`noise: 1` avoids visible bands in the gradient. If you prefer to draw it yourself, you only need the colours. They are hexadecimal, without a `#` in front.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/blur_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/blur_light.svg" width="100%" alt="From the thumb of a cover, ultraBlur.colors() gives four hex colours: topLeft 003900, topRight 067203, bottomLeft 067203, bottomRight 037203. From those, ultraBlur.imageUrl() gives the address of a PNG made by the server."></picture>

When you read an album with `library.item`, the colours may already be in `ultraBlurColors`, which saves a request.

## The rows of the home screen

A hub is a titled row of items, chosen by the server. Ask for the ones of a library, or use `global` for a mix of the whole server:

```dart
final hubs = await plex.hubs.forSection(sectionId: music.id, count: 12);

for (final hub in hubs) {
  if (hub.items.isEmpty) continue;
  addRow(title: hub.title, items: hub.items, showAll: hub.more);
}
```

Each hub has up to `count` items, 16 by default. When `more` is true there are others, and you can show a "See all" button.

### Opening the whole row

```dart
final items = await plex.hubs.drill(
  hubKeyOrIdentifier: hub.key,
  start: 0,
  size: 50,
);
```

Use `hub.key` here. The similar field `hub.hubKey` points only to the items that you already have.

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/hubs_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/hubs_light.svg" width="100%" alt="A PlexHub, Recently Added Music, with 5 albums, size 5 and more true. hubs.drill() opens every item a page at a time: a value that starts with a slash is taken as the path, anything else is a hubIdentifier asked at /hubs/{identifier}/items."></picture>

### Continue listening or watching

These two return the items directly, without a hub around them:

```dart
final everywhere = await plex.hubs.continueWatching();
final inMovies = await plex.hubs.sectionOnDeck(sectionId: movies.id);
```

The first mixes all the libraries. The second is for one library, and suggests what comes next.

### Rows for an album or an artist

On the page of an item you can add rows such as "More by this artist":

```dart
final rows = await plex.hubs.forMetadata(metadataId: album.ratingKey);
```

This one is for music. For movies and shows use `related`. When something has finished playing, `postplay` suggests what to play next.

## Choosing which rows appear

The administrator of a server can decide which rows a library shows, and where:

```dart
final rows = await plex.hubs.manage(sectionId: music.id);

await plex.hubs.updateVisibility(
  sectionId: music.id,
  identifier: rows.first.hubIdentifier,
  promotedToOwnHome: true,
);
```

<picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/visibility_dark.svg"><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/visibility_light.svg" width="100%" alt="updateVisibility() takes a sectionId, a hub identifier and three flags. promotedToRecommended shows the row on the Recommended page of the library, promotedToOwnHome on your home page, promotedToSharedHome on that of the people you share with."></picture>

A flag that you leave out stays as it was. You can also change the order with `move`, or add a row of your own with `createCustom`. `resetSection` goes back to the original rows and deletes the ones you added. The [PlexHubsApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexHubsApi-class.html) reference describes them all.
