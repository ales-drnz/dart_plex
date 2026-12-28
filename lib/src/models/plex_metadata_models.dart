// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

library;

import '../parsing/plex_json.dart';
import '../plex_vocabulary.dart';
import 'plex_base_models.dart';
import 'plex_hub_models.dart';
import 'plex_media_models.dart';
import 'plex_server_models.dart';
import 'plex_ultra_blur_models.dart';

// ---------------------------------------------------------------------------
// Metadata items (artists, albums, tracks, movies, episodes, …)
// ---------------------------------------------------------------------------

/// A single item under `/library/metadata/{ratingKey}` (or as an entry in
/// any list response). Generic across types — the [type] tag tells you
/// which fields are meaningful.
///
/// {@category Library}
final class PlexMetadata {
  /// `ratingKey` — the numeric id used in every `/library/metadata/...`
  /// path. Always present.
  final String ratingKey;

  /// `key` — the relative path to the item's metadata (e.g.
  /// `/library/metadata/12345/children`). Differs from [ratingKey] for
  /// some endpoint shapes.
  final String key;

  /// Globally unique Plex `guid` (e.g. `plex://album/...`).
  final String? guid;

  /// Item kind — determines which fields below are meaningful.
  final PlexMetadataType type;

  /// Display title.
  final String title;

  /// Optional sort title used by Plex when ordering alphabetically.
  final String? titleSort;

  /// Original-language title when localised differently from [title].
  ///
  /// On a track it is the artist of the track, when that is not the one of
  /// the album: in a compilation [grandparentTitle] is `Various Artists`,
  /// and the name to show is here.
  final String? originalTitle;

  /// Long-form description / synopsis.
  final String? summary;

  /// Release year (4-digit), when known.
  final int? year;

  /// Parent (album for tracks, artist for albums, season for episodes).
  /// `ratingKey` of the parent item.
  final String? parentRatingKey;

  /// Relative `/library/metadata/...` path of the parent.
  final String? parentKey;

  /// Display title of the parent.
  final String? parentTitle;

  /// Parent thumbnail path, relative to the server root.
  final String? parentThumb;

  /// Parent index (e.g. season number for episodes, disc number for
  /// tracks).
  final int? parentIndex;

  /// Grandparent (artist for tracks, show for episodes).
  final String? grandparentRatingKey;

  /// Relative `/library/metadata/...` path of the grandparent.
  final String? grandparentKey;

  /// Display title of the grandparent.
  final String? grandparentTitle;

  /// Grandparent thumbnail path.
  final String? grandparentThumb;

  /// Thumbnail path, relative to the server root.
  final String? thumb;

  /// Art / backdrop path, relative to the server root.
  final String? art;

  /// Track / episode index within its parent.
  final int? index;

  /// Duration, in milliseconds (Plex uses ms, not 100ns ticks); see
  /// [duration].
  final int? durationMs;

  /// User rating, 0..10 (used for favorites — `userRating == 10` means
  /// "favourite" in the music UI).
  final double? userRating;

  /// Critics' rating, 0..10 (`rating`).
  final double? rating;

  /// Audience rating, 0..10 (`audienceRating`), next to the critics' in
  /// [rating].
  final double? audienceRating;

  /// Age rating (`contentRating`), as the country of the library writes
  /// it: `PG-13`, `TV-MA`, `it/T`.
  final String? contentRating;

  /// The studio of a film or show, the record label of an album
  /// (`studio`).
  final String? studio;

  /// The tagline of a film (`tagline`).
  final String? tagline;

  /// The item's ids in other databases (`Guid`): `imdb://tt0133093`,
  /// `tmdb://603`, `mbid://…`. Only an item read by its key
  /// (`PlexLibraryApi.item`) has them: in a list this is empty, as it is for
  /// an item that was not matched.
  final List<String> guids;

  /// Number of times the user has played this item to completion.
  final int? viewCount;

  /// Resume position from the last partial playback, in milliseconds; see
  /// [viewOffset].
  final int? viewOffsetMs;

  /// Timestamp of the most recent playback (UTC).
  final DateTime? lastViewedAt;

  /// Timestamp when the item was added to the library (UTC).
  final DateTime? addedAt;

  /// Timestamp of the last metadata update (UTC).
  final DateTime? updatedAt;

  /// Audio/video container/codec metadata. Empty for items where Plex
  /// hasn't surfaced any `<Media>` nodes (e.g. artist roots).
  final List<PlexMedia> media;

  /// Genres, tags, moods, …
  final List<String> genres;

  /// Mood tags (typically music-only).
  final List<String> moods;

  /// Style tags (typically music-only).
  final List<String> styles;

  /// The `Role` tags: performers, one name per entry, in the server's
  /// order. On a track these are its artists when there is more than one
  /// (a featured artist, a collaboration); empty when the server sent
  /// none, which is the usual case for a single-artist track.
  final List<String> roles;

  /// Release date (`originallyAvailableAt`, a calendar date), when known.
  final DateTime? originallyAvailableAt;

  /// The parent's year — a track's album year (`parentYear`).
  final int? parentYear;

  /// Number of leaves under the item (`leafCount`): an album's tracks.
  /// On PMS 1.43.2 it comes with the item details and
  /// `PlexLibraryApi.recentlyAdded`, not with section listings or
  /// `/children`.
  final int? leafCount;

  /// How many of those leaves were played (`viewedLeafCount`).
  final int? viewedLeafCount;

  /// Number of children (`childCount`): an artist's albums, when the
  /// response carries it. On PMS 1.43.2 search hubs do; section listings
  /// and the artist's own details do not — use
  /// `PlexLibraryApi.countChildren` there.
  final int? childCount;

  /// How many times the item was skipped (`skipCount`).
  final int? skipCount;

  /// When the user last rated the item (`lastRatedAt`).
  final DateTime? lastRatedAt;

  /// The library section the item belongs to (`librarySectionID`); in
  /// item details, not in section listings.
  final String? librarySectionId;

  /// That section's title (`librarySectionTitle`).
  final String? librarySectionTitle;

  /// The parent's `guid`.
  final String? parentGuid;

  /// The grandparent's `guid`.
  final String? grandparentGuid;

  /// Sonic distance from the seed, on items from
  /// `PlexLibraryApi.nearestToTrack` (`distance`; smaller is closer).
  final double? distance;

  /// Search relevance, on items from search (`score`).
  final double? score;

  /// Corner colours for an UltraBlur background, when the item details
  /// carry them (`UltraBlurColors`).
  final PlexUltraBlurColors? ultraBlurColors;

  /// The entry id inside a regular playlist (`playlistItemID`), present
  /// only on items read from `/playlists/{id}/items`.
  ///
  /// It names one *entry*, not the track: pass it to
  /// `PlexPlaylistsApi.removeItem` / `PlexPlaylistsApi.moveItem`. Kept as
  /// a `String` like [ratingKey] and the ids those methods take.
  final String? playlistItemId;

  /// The edition of a movie or show (`editionTitle`): "Director's Cut",
  /// "Extended"…; `null` for the plain one.
  final String? editionTitle;

  /// Intro, credits and commercial markers (`Marker`). Only in item
  /// details asked with `includeMarkers` (`PlexLibraryApi.item`).
  final List<PlexMarker> markers;

  /// Chapters (`Chapter`). Only in item details asked with
  /// `includeChapters` (`PlexLibraryApi.item`).
  final List<PlexChapter> chapters;

  /// The artwork list (`Image`): poster, background, square background,
  /// logo, … — see [squareArt] and [logo].
  final List<PlexImage> images;

  /// The entry id inside a server play queue (`playQueueItemID`), present
  /// only on items read from `PlexPlayQueuesApi`: what
  /// `PlexPlaybackApi.timeline(playQueueItemID:)` and the play queue's
  /// move and remove calls take.
  final int? playQueueItemId;

  /// Whether the server fills the playlist or collection from a saved
  /// search (`smart`): its items cannot be added, removed or moved by hand.
  /// `false` when the server does not say.
  final bool smart;

  /// What a playlist holds (`playlistType`): audio, video or photo.
  final PlexMediaType? playlistType;

  /// Path of the cover the server composes from the items (`composite`),
  /// relative to the server root. A playlist usually has this and no
  /// [thumb]; it goes to `PlexImagesApi.transcodeUrl` the same way.
  final String? composite;

  /// Trailers and other extras (`Extras`). Only with
  /// `PlexItemOptions.includeExtras`.
  final List<PlexMetadata> extras;

  /// Rows of related items (`Related`). Only with
  /// `PlexItemOptions.includeRelated`.
  final List<PlexHub> related;

  /// The most played tracks of an artist (`PopularLeaves`). Only with
  /// `PlexItemOptions.includePopularLeaves`.
  final List<PlexMetadata> popularLeaves;

  /// The episode to watch next of a show (`OnDeck`). Only with
  /// `PlexItemOptions.includeOnDeck`.
  final PlexMetadata? onDeck;

  /// The radio stations of an artist (`Stations`). Only with
  /// `PlexItemOptions.includeStations`.
  final List<PlexMetadata> stations;

  /// What critics wrote (`Review`). Only with
  /// `PlexItemOptions.includeReviews`.
  final List<PlexReview> reviews;

  /// The item's own settings (`Preferences`). Only with
  /// `PlexItemOptions.includePreferences`.
  final List<PlexSetting> preferences;

  /// Full raw map — keep around for fields not lifted onto strongly
  /// typed properties yet.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Creates a metadata item; only [ratingKey], [key], [type], [title],
  /// [media], [genres], [moods], [styles] and [raw] are required.
  const PlexMetadata({
    required this.ratingKey,
    required this.key,
    required this.type,
    required this.title,
    required this.media,
    required this.genres,
    required this.moods,
    required this.styles,
    this.raw,
    this.guid,
    this.titleSort,
    this.originalTitle,
    this.summary,
    this.year,
    this.parentRatingKey,
    this.parentKey,
    this.parentTitle,
    this.parentThumb,
    this.parentIndex,
    this.grandparentRatingKey,
    this.grandparentKey,
    this.grandparentTitle,
    this.grandparentThumb,
    this.thumb,
    this.art,
    this.index,
    this.durationMs,
    this.userRating,
    this.rating,
    this.viewCount,
    this.viewOffsetMs,
    this.lastViewedAt,
    this.addedAt,
    this.updatedAt,
    this.playlistItemId,
    this.playQueueItemId,
    this.originallyAvailableAt,
    this.parentYear,
    this.leafCount,
    this.viewedLeafCount,
    this.childCount,
    this.skipCount,
    this.lastRatedAt,
    this.librarySectionId,
    this.librarySectionTitle,
    this.parentGuid,
    this.grandparentGuid,
    this.distance,
    this.score,
    this.ultraBlurColors,
    this.roles = const [],
    this.editionTitle,
    this.markers = const [],
    this.chapters = const [],
    this.images = const [],
    this.smart = false,
    this.playlistType,
    this.composite,
    this.audienceRating,
    this.contentRating,
    this.studio,
    this.tagline,
    this.guids = const [],
    this.extras = const [],
    this.related = const [],
    this.popularLeaves = const [],
    this.onDeck,
    this.stations = const [],
    this.reviews = const [],
    this.preferences = const [],
  });

  /// Parses one `<Video>` / `<Track>` / `<Directory>` metadata entry. The
  /// input is the inner item map — caller is responsible for unwrapping the
  /// `MediaContainer` envelope first.
  factory PlexMetadata.fromJson(Map<String, Object?> json) {
    return PlexMetadata(
      ratingKey: asString(json['ratingKey']) ?? '',
      key: asString(json['key']) ?? '',
      guid: asString(json['guid']),
      type: PlexMetadataType.fromWire(asString(json['type'])),
      title: asString(json['title']) ?? '',
      titleSort: asString(json['titleSort']),
      originalTitle: asString(json['originalTitle']),
      summary: asString(json['summary']),
      year: asInt(json['year']),
      parentRatingKey: asString(json['parentRatingKey']),
      parentKey: asString(json['parentKey']),
      parentTitle: asString(json['parentTitle']),
      parentThumb: asString(json['parentThumb']),
      parentIndex: asInt(json['parentIndex']),
      grandparentRatingKey: asString(json['grandparentRatingKey']),
      grandparentKey: asString(json['grandparentKey']),
      grandparentTitle: asString(json['grandparentTitle']),
      grandparentThumb: asString(json['grandparentThumb']),
      thumb: asString(json['thumb']),
      art: asString(json['art']),
      index: asInt(json['index']),
      durationMs: asInt(json['duration']),
      userRating: asDouble(json['userRating']),
      rating: asDouble(json['rating']),
      viewCount: asInt(json['viewCount']),
      viewOffsetMs: asInt(json['viewOffset']),
      lastViewedAt: asEpochSeconds(json['lastViewedAt']),
      addedAt: asEpochSeconds(json['addedAt']),
      updatedAt: asEpochSeconds(json['updatedAt']),
      media: asObjectList(json['Media'], PlexMedia.fromJson),
      genres: tagNames(json['Genre']),
      moods: tagNames(json['Mood']),
      styles: tagNames(json['Style']),
      roles: tagNames(json['Role']),
      playlistItemId: asString(json['playlistItemID']),
      playQueueItemId: asInt(json['playQueueItemID']),
      originallyAvailableAt: asCalendarDate(json['originallyAvailableAt']),
      parentYear: asInt(json['parentYear']),
      leafCount: asInt(json['leafCount']),
      viewedLeafCount: asInt(json['viewedLeafCount']),
      childCount: asInt(json['childCount']),
      skipCount: asInt(json['skipCount']),
      lastRatedAt: asEpochSeconds(json['lastRatedAt']),
      librarySectionId: asString(json['librarySectionID']),
      librarySectionTitle: asString(json['librarySectionTitle']),
      parentGuid: asString(json['parentGuid']),
      grandparentGuid: asString(json['grandparentGuid']),
      distance: asDouble(json['distance']),
      score: asDouble(json['score']),
      ultraBlurColors: json['UltraBlurColors'] is Map<String, Object?>
          ? PlexUltraBlurColors.fromJson(
              json['UltraBlurColors'] as Map<String, Object?>,
            )
          : null,
      editionTitle: asString(json['editionTitle']),
      markers: asObjectList(json['Marker'], PlexMarker.fromJson),
      chapters: asObjectList(json['Chapter'], PlexChapter.fromJson),
      images: asObjectList(json['Image'], PlexImage.fromJson),
      smart: asBool(json['smart']),
      playlistType: switch (asString(json['playlistType'])) {
        final type? => PlexMediaType(type),
        null => null,
      },
      composite: asString(json['composite']),
      audienceRating: asDouble(json['audienceRating']),
      contentRating: asString(json['contentRating']),
      studio: asString(json['studio']),
      tagline: asString(json['tagline']),
      guids: _guids(json['Guid']),
      extras: _inside(json['Extras'], 'Metadata', PlexMetadata.fromJson),
      related: _inside(json['Related'], 'Hub', PlexHub.fromJson),
      popularLeaves: _inside(
        json['PopularLeaves'],
        'Metadata',
        PlexMetadata.fromJson,
      ),
      onDeck: _inside(
        json['OnDeck'],
        'Metadata',
        PlexMetadata.fromJson,
      ).firstOrNull,
      stations: _inside(json['Stations'], 'Metadata', PlexMetadata.fromJson),
      reviews: asObjectList(json['Review'], PlexReview.fromJson),
      preferences: _inside(
        json['Preferences'],
        'Setting',
        PlexSetting.fromJson,
      ),
      raw: kept(json),
    );
  }

  /// How long the item plays, or `null` when the server does not say
  /// ([durationMs]).
  Duration? get duration => _milliseconds(durationMs);

  /// Where to resume playback, or `null` when there is nothing to resume
  /// ([viewOffsetMs]).
  Duration? get viewOffset => _milliseconds(viewOffsetMs);

  /// The [key] entries of a container inside the item. One entry may come as
  /// the object itself, not in a list.
  static List<T> _inside<T>(
    Object? container,
    String key,
    T Function(Map<String, Object?>) parser,
  ) {
    if (container is! Map<String, Object?>) return const [];
    return switch (container[key]) {
      final Map<String, Object?> one => [parser(one)],
      final entries => asObjectList(entries, parser),
    };
  }

  static List<String> _guids(Object? v) => v is! List
      ? const []
      : [
          for (final e in v)
            if (e case {'id': final String id}) id,
        ];

  static Duration? _milliseconds(int? ms) =>
      ms == null ? null : Duration(milliseconds: ms);

  /// The square background (`backgroundSquare` in [images]), a 1:1 art
  /// for grids and widgets; `null` when the item has none.
  String? get squareArt => _image('backgroundSquare');

  /// The logo (`clearLogo` in [images]): the title as a transparent
  /// image, for overlays.
  String? get logo => _image('clearLogo');

  String? _image(String type) =>
      images.where((i) => i.type == type).firstOrNull?.url;

  /// The [markers] of [type].
  List<PlexMarker> markersOf(PlexMarkerType type) => [
    for (final m in markers)
      if (m.type == type) m,
  ];

  /// Version of [thumb] — the timestamp PMS appends to it
  /// (`/library/metadata/123/thumb/1791659974`), or `null` when there is
  /// no thumb.
  ///
  /// It changes whenever the artwork does (verified on PMS 1.43.2: each
  /// new poster upload gets a new one), so put it in an artwork cache key
  /// and a cover replaced on the server is fetched again. A track without
  /// art of its own carries its album's thumb, version included.
  String? get thumbVersion => PlexArtwork.versionOf(thumb);

  /// Version of [art] (the backdrop); see [thumbVersion].
  String? get artVersion => PlexArtwork.versionOf(art);

  /// Version of [parentThumb] (a track's album cover); see [thumbVersion].
  String? get parentThumbVersion => PlexArtwork.versionOf(parentThumb);

  /// Version of [grandparentThumb] (a track's artist image); see
  /// [thumbVersion].
  String? get grandparentThumbVersion =>
      PlexArtwork.versionOf(grandparentThumb);

  /// The first selected audio stream of the first media part, or the first
  /// audio stream when none is flagged. Streams (and so [PlexStream.gain]
  /// and the other loudness fields) are in the full item from
  /// `PlexLibraryApi.item`; list responses usually leave them out.
  PlexStream? get audioStream {
    for (final m in media) {
      for (final part in m.parts) {
        final audio = part.streams.where((s) => s.isAudio);
        if (audio.isEmpty) continue;
        return audio.firstWhere((s) => s.selected, orElse: () => audio.first);
      }
    }
    return null;
  }

  /// True when [userRating] indicates a favourite (>= 10 on Plex's 0..10
  /// scale).
  bool get isFavorite => (userRating ?? 0) >= 10;

  @override
  String toString() => 'PlexMetadata(${type.name} $ratingKey, $title)';
}

/// A span of a video the server marked (`Marker`): an intro or credits to
/// skip, a commercial break.
///
/// {@category Library}
final class PlexMarker {
  /// Marker id: what `PlexLibraryApi.editMarker` and
  /// `PlexLibraryApi.deleteMarker` take.
  final int? id;

  /// What it marks.
  final PlexMarkerType type;

  /// Where it starts (`startTimeOffset`).
  final Duration start;

  /// Where it ends (`endTimeOffset`).
  final Duration end;

  /// For credits: whether these are the final credits (`final`), after
  /// which nothing of the item remains.
  final bool isFinal;

  /// The name given to a bookmark (`Attributes.title`).
  final String? title;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a marker.
  const PlexMarker({
    required this.type,
    required this.start,
    required this.end,
    this.id,
    this.isFinal = false,
    this.title,
    this.raw,
  });

  /// Parses one `Marker`.
  factory PlexMarker.fromJson(Map<String, Object?> json) => PlexMarker(
    // PMS 1.43.6 sends it inside `Attributes`; the API document, beside
    // the type.
    id: asInt(json['id'] ?? asObject(json['Attributes'])?['id']),
    type: switch (asString(json['type'])) {
      'credit' => PlexMarkerType.credits,
      final t => PlexMarkerType(t ?? ''),
    },
    start: Duration(milliseconds: asInt(json['startTimeOffset']) ?? 0),
    end: Duration(milliseconds: asInt(json['endTimeOffset']) ?? 0),
    isFinal: asBool(json['final']),
    title: asString(json['title'] ?? asObject(json['Attributes'])?['title']),
    raw: kept(json),
  );
}

/// A chapter of a video (`Chapter`).
///
/// {@category Library}
final class PlexChapter {
  /// Chapter id.
  final int? id;

  /// Position among the chapters (`index`).
  final int? index;

  /// Name (`tag`).
  final String? title;

  /// Where it starts (`startTimeOffset`).
  final Duration start;

  /// Where it ends (`endTimeOffset`).
  final Duration end;

  /// Thumbnail path.
  final String? thumb;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a chapter.
  const PlexChapter({
    required this.start,
    required this.end,
    this.id,
    this.index,
    this.title,
    this.thumb,
    this.raw,
  });

  /// Parses one `Chapter`.
  factory PlexChapter.fromJson(Map<String, Object?> json) => PlexChapter(
    id: asInt(json['id']),
    index: asInt(json['index']),
    title: asString(json['tag']) ?? asString(json['title']),
    start: Duration(milliseconds: asInt(json['startTimeOffset']) ?? 0),
    end: Duration(milliseconds: asInt(json['endTimeOffset']) ?? 0),
    thumb: asString(json['thumb']),
    raw: kept(json),
  );
}

/// One entry of [PlexMetadata.images].
///
/// {@category Images and hubs}
final class PlexImage {
  /// What the image is for: `coverPoster`, `background`,
  /// `backgroundSquare`, `banner`, `clearLogo`, `snapshot`.
  final String type;

  /// Its path on the server, or an absolute URL.
  final String url;

  /// Text for accessibility (`alt`).
  final String? alt;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds an image entry.
  const PlexImage({required this.type, required this.url, this.alt, this.raw});

  /// Parses one `Image`.
  factory PlexImage.fromJson(Map<String, Object?> json) => PlexImage(
    type: asString(json['type']) ?? '',
    url: asString(json['url']) ?? '',
    alt: asString(json['alt']),
    raw: kept(json),
  );
}

// ---------------------------------------------------------------------------
// Artwork
// ---------------------------------------------------------------------------

/// Helpers for PMS artwork paths.
///
/// {@category Images and hubs}
abstract final class PlexArtwork {
  /// The version PMS appends to an artwork path —
  /// `/library/metadata/123/thumb/1791659974` → `'1791659974'` — or
  /// `null` when [path] is null or carries none.
  ///
  /// The version is a Unix timestamp that changes with the image, so it
  /// belongs in any cache key for that image. Paths that are not
  /// `…/thumb/{n}`, `…/art/{n}`, `…/banner/{n}` or `…/theme/{n}` (an
  /// absolute URL from an agent, a `composite` path) give `null`, and so does
  /// one that is badly encoded.
  static String? versionOf(String? path) {
    if (path == null) return null;
    final uri = Uri.tryParse(path);
    if (uri == null) return null;
    final List<String> segments;
    try {
      segments = uri.pathSegments;
    } on FormatException {
      return null; // `%E0`: no UTF-8 once decoded.
    }
    if (segments.length < 2) return null;
    final kind = segments[segments.length - 2];
    final version = segments.last;
    const kinds = {'thumb', 'art', 'banner', 'theme', 'clearLogo'};
    if (!kinds.contains(kind)) return null;
    if (version.isEmpty || int.tryParse(version) == null) return null;
    return version;
  }
}

/// What a critic wrote about an item (`Review`).
///
/// {@category Library}
final class PlexReview {
  /// Who wrote it (`tag`).
  final String author;

  /// What it says.
  final String? text;

  /// Where it was published.
  final String? source;

  /// The address of the whole review.
  final String? link;

  /// The picture that goes with the verdict, as a Plex image name such as
  /// `rottentomatoes://image.review.fresh`.
  final String? image;

  /// The decoded entry.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a review.
  const PlexReview({
    required this.author,
    this.text,
    this.source,
    this.link,
    this.image,
    this.raw,
  });

  /// Parses one `Review`.
  factory PlexReview.fromJson(Map<String, Object?> json) => PlexReview(
    author: asString(json['tag']) ?? '',
    text: asString(json['text']),
    source: asString(json['source']),
    link: asString(json['link']),
    image: asString(json['image']),
    raw: kept(json),
  );
}
