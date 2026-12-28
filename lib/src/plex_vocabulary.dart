// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The words Plex's list and playback endpoints take — sort keys, media
/// types, marker types, streaming protocols — as types instead of
/// strings.
///
/// PMS does not say what is wrong with a value it does not know: on
/// 1.43.6 a misspelt `sort=titelSort` is a plain 500, and a misspelt
/// direction (`titleSort:dsc`) answers 200 as if it were not there. A
/// typed value makes the misspelling a compile error. The open sets
/// (sort keys, media and marker types) are extension types over the wire
/// string, so a value this package does not list yet is one constructor
/// away: `PlexSort('mediaBitrate')`. The closed ones are enums.
/// @docImport 'api/plex_account_api.dart';
/// @docImport 'api/plex_images_api.dart';
/// @docImport 'api/plex_streaming_api.dart';
/// @docImport 'plex_models.dart';
library;

/// A sort order, as sent in `sort`: a field, optionally with `:asc` or
/// `:desc`, several joined with `,`.
///
/// ```dart
/// plex.library.allByType(
///   sectionId: id,
///   type: PlexMetadataType.album,
///   sort: PlexSort.addedAt.desc,
/// );
/// ```
///
/// Which fields a section sorts by is the section's to say: the
/// constants are the ones PMS 1.43.2 offers on music and movie sections
/// (`/library/sections/{id}/sorts`, or `includeMeta=1`), plus the
/// watchlist's [watchlistedAt]. Any other is `PlexSort('field')`.
///
/// {@category Library}
extension type const PlexSort(String wire) implements String {
  /// `titleSort` — by sort title, A to Z.
  static const titleSort = PlexSort('titleSort');

  /// `addedAt` — when the item was added.
  static const addedAt = PlexSort('addedAt');

  /// `updatedAt` — when its metadata last changed.
  static const updatedAt = PlexSort('updatedAt');

  /// `lastViewedAt` — when it was last played.
  static const lastViewedAt = PlexSort('lastViewedAt');

  /// `lastRatedAt` — when it was last rated.
  static const lastRatedAt = PlexSort('lastRatedAt');

  /// `originallyAvailableAt` — release date.
  static const originallyAvailableAt = PlexSort('originallyAvailableAt');

  /// `year`.
  static const year = PlexSort('year');

  /// `rating` — critic rating.
  static const rating = PlexSort('rating');

  /// `audienceRating`.
  static const audienceRating = PlexSort('audienceRating');

  /// `userRating` — the user's own rating.
  static const userRating = PlexSort('userRating');

  /// `ratingCount` — how many ratings (popularity, on tracks).
  static const ratingCount = PlexSort('ratingCount');

  /// `viewCount` — plays.
  static const viewCount = PlexSort('viewCount');

  /// `skipCount` — skips.
  static const skipCount = PlexSort('skipCount');

  /// `duration`.
  static const duration = PlexSort('duration');

  /// `index` — position in the parent (track number, episode number).
  static const index = PlexSort('index');

  /// `mediaHeight` — video resolution.
  static const mediaHeight = PlexSort('mediaHeight');

  /// `mediaBitrate`.
  static const mediaBitrate = PlexSort('mediaBitrate');

  /// `mediaSize` — file size.
  static const mediaSize = PlexSort('mediaSize');

  /// `random` — a shuffled order, a new one for each request.
  ///
  /// The server takes no seed: PMS 1.43.6 accepts `random:42` and shuffles
  /// again all the same. The pages of a listing sorted this way can
  /// therefore repeat an item or miss one. To page through a shuffled list,
  /// use a play queue, or read the keys once and shuffle them in the app.
  static const random = PlexSort('random');

  /// `watchlistedAt` — when the item was added to the watchlist
  /// ([PlexAccountApi.watchlist] only).
  static const watchlistedAt = PlexSort('watchlistedAt');

  /// The same order with its last field ascending (`field:asc`;
  /// `a,b:asc` for `a.then(b)`).
  PlexSort get asc => PlexSort('${_field(wire)}:asc');

  /// The same order with its last field descending (`field:desc`).
  PlexSort get desc => PlexSort('${_field(wire)}:desc');

  /// This order, then [next] for ties (`a,b`).
  PlexSort then(PlexSort next) => PlexSort('$wire,${next.wire}');

  /// [wire] without the direction of its last field.
  static String _field(String wire) {
    final comma = wire.lastIndexOf(',');
    final colon = wire.lastIndexOf(':');
    return colon <= comma ? wire : wire.substring(0, colon);
  }
}

/// A media type, as sent in a playlist's or play queue's `type` and
/// `playlistType`: `audio`, `video` or `photo`.
///
/// {@category Playlists}
extension type const PlexMediaType(String wire) implements String {
  /// `audio` — music.
  static const audio = PlexMediaType('audio');

  /// `video` — movies, episodes, clips.
  static const video = PlexMediaType('video');

  /// `photo`.
  static const photo = PlexMediaType('photo');
}

/// The kind of a [PlexMarker], as in `Marker.type` and the marker
/// endpoints' `type`.
///
/// {@category Library}
extension type const PlexMarkerType(String wire) implements String {
  /// `intro` — a show's opening, to skip.
  static const intro = PlexMarkerType('intro');

  /// `credits` — the end credits. PMS sends `credits` (as python-plexapi
  /// reads it); the API document's `credit` is read as this too.
  static const credits = PlexMarkerType('credits');

  /// `commercial` — an ad break (Live TV recordings, with commercial
  /// detection on).
  static const commercial = PlexMarkerType('commercial');

  /// `bookmark` — a user bookmark.
  static const bookmark = PlexMarkerType('bookmark');

  /// `resume` — a resume point.
  static const resume = PlexMarkerType('resume');
}

/// An image format, as sent in `format` to the image transcoder
/// (`/photo/:/transcode`, [PlexImagesApi.transcodeUrl]).
///
/// Without it PMS answers a JPEG. `Accept: image/webp` does not change
/// that; only the parameter does. Any other format the server knows is
/// `PlexImageFormat('name')`.
///
/// {@category Images and hubs}
extension type const PlexImageFormat(String wire) implements String {
  /// `webp` — on PMS 1.43.2 a 1000-px cover is about a fifth of the JPEG
  /// (2 234 against 12 005 bytes, at the same `width` and `height`).
  static const webp = PlexImageFormat('webp');

  /// `jpeg` — what PMS sends when no format is asked for.
  static const jpeg = PlexImageFormat('jpeg');

  /// `png` — lossless.
  static const png = PlexImageFormat('png');
}

/// How a transcode reaches the player, as in `protocol` on the universal
/// transcoder ([PlexStreamingApi.startVideoTranscode],
/// [PlexStreamingApi.startAudioTranscode]).
///
/// {@category Streaming}
enum PlexStreamingProtocol {
  /// HLS: an `.m3u8` playlist of MPEG-TS segments. The default, and what
  /// AVPlayer and ExoPlayer play natively.
  hls('hls', 'm3u8', 'mpegts'),

  /// MPEG-DASH: an `.mpd` manifest of fragmented MP4 segments.
  dash('dash', 'mpd', 'mp4'),

  /// One progressive stream over plain HTTP, in a Matroska container for
  /// video (no seeking past what has been transcoded).
  http('http', 'mkv', 'mkv');

  /// The `protocol` value.
  final String wire;

  /// The extension of the `start` URL (`start.m3u8`, …).
  final String extension;

  /// The container the transcoder writes for video.
  final String videoContainer;

  const PlexStreamingProtocol(this.wire, this.extension, this.videoContainer);
}

/// Which part of the watchlist [PlexAccountApi.watchlist] lists.
///
/// {@category Client and sign-in}
enum PlexWatchlistFilter {
  /// Everything on it.
  all,

  /// What can be watched now on one of the user's servers or services.
  available,

  /// What has been released.
  released,
}

/// How the subtitles of a converted film travel
/// (`PlexTranscodeOptions.subtitles`).
///
/// {@category Streaming}
enum PlexSubtitleMode {
  /// The server chooses from the client profile.
  auto('auto'),

  /// Drawn on the picture.
  burn('burn'),

  /// None.
  none('none'),

  /// In a file of their own, which the player asks for.
  sidecar('sidecar'),

  /// Inside the container, beside the picture and the sound.
  embedded('embedded'),

  /// In segments of their own, beside those of an HLS or DASH stream.
  segmented('segmented');

  /// The `subtitles` value.
  final String wire;

  const PlexSubtitleMode(this.wire);
}

/// What the server does with styled subtitles that a player cannot draw
/// (`PlexTranscodeOptions.advancedSubtitles`).
///
/// {@category Streaming}
enum PlexAdvancedSubtitleMode {
  /// Draws them on the picture, with their style.
  burn('burn'),

  /// Turns them into plain text, without part of their style.
  text('text');

  /// The `advancedSubtitles` value.
  final String wire;

  const PlexAdvancedSubtitleMode(this.wire);
}

/// Where a player is (`PlexTranscodeOptions.location`).
///
/// {@category Streaming}
enum PlexNetworkLocation {
  /// On the server's own network.
  lan('lan'),

  /// Elsewhere.
  wan('wan'),

  /// On a mobile network.
  cellular('cellular');

  /// The `location` value.
  final String wire;

  const PlexNetworkLocation(this.wire);
}
