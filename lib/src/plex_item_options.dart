// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'api/plex_activities_api.dart';
/// @docImport 'api/plex_library_api.dart';
/// @docImport 'models/plex_media_models.dart';
/// @docImport 'models/plex_metadata_models.dart';
library;

/// What else to read with an item, and what the server checks first, for
/// [PlexLibraryApi.item] and [PlexLibraryApi.items].
///
/// ```dart
/// final film = await plex.library.item(
///   ratingKey: ratingKey,
///   options: const PlexItemOptions(includeExtras: true, checkFiles: true),
/// );
/// print(film?.extras.length);
/// ```
///
/// {@category Library}
final class PlexItemOptions {
  /// Adds the trailers and other extras, as [PlexMetadata.extras].
  final bool includeExtras;

  /// Adds the rows of related items, as [PlexMetadata.related].
  final bool includeRelated;

  /// Adds the most played tracks of an artist, as
  /// [PlexMetadata.popularLeaves].
  final bool includePopularLeaves;

  /// Adds the episode to watch next of a show, as [PlexMetadata.onDeck].
  final bool includeOnDeck;

  /// Adds the reviews of critics, as [PlexMetadata.reviews].
  final bool includeReviews;

  /// Adds the radio stations of an artist, as [PlexMetadata.stations].
  final bool includeStations;

  /// Adds the item's own settings, as [PlexMetadata.preferences]. They are
  /// changed with [PlexLibraryApi.setItemPreferences].
  final bool includePreferences;

  /// Adds how loud each track starts and ends, as [PlexStream.startRamp] and
  /// [PlexStream.endRamp], where the server has analysed the loudness.
  final bool includeLoudnessRamps;

  /// Adds what each file needs to be played at any moment, as
  /// [PlexPart.requiredBandwidths], where the server has worked it out.
  final bool includeBandwidths;

  /// Adds the versions of the item in online sources to its media.
  final bool includeExternalMedia;

  /// Looks at each file on disk before it answers, and sets
  /// [PlexPart.exists] and [PlexPart.accessible].
  final bool checkFileAvailability;

  /// As [checkFileAvailability], and reads a file again when it has changed.
  final bool checkFiles;

  /// As [checkFiles], after the answer: an activity follows it (see
  /// [PlexActivitiesApi]).
  final bool asyncCheckFiles;

  /// Skips the look at local metadata and the analysis that the server does
  /// before it answers. The answer comes sooner.
  final bool skipRefresh;

  /// Looks at local metadata after the answer and not before.
  final bool asyncRefreshLocalMediaAgent;

  /// Analyses the file after the answer and not before.
  final bool asyncRefreshAnalysis;

  /// Adds to the item what its online source knows, after the answer. For
  /// one item, asked for by the administrator.
  final bool asyncAugmentMetadata;

  /// How many of those additions to make, with [asyncAugmentMetadata].
  final int? augmentCount;

  /// What to add and check; nothing by default.
  const PlexItemOptions({
    this.includeExtras = false,
    this.includeRelated = false,
    this.includePopularLeaves = false,
    this.includeOnDeck = false,
    this.includeReviews = false,
    this.includeStations = false,
    this.includePreferences = false,
    this.includeLoudnessRamps = false,
    this.includeBandwidths = false,
    this.includeExternalMedia = false,
    this.checkFileAvailability = false,
    this.checkFiles = false,
    this.asyncCheckFiles = false,
    this.skipRefresh = false,
    this.asyncRefreshLocalMediaAgent = false,
    this.asyncRefreshAnalysis = false,
    this.asyncAugmentMetadata = false,
    this.augmentCount,
  });
}

/// What [PlexItemOptions] sends. Not exported.
extension PlexItemOptionsQuery on PlexItemOptions {
  /// The flags that are on.
  Map<String, Object?> get query => {
    if (includeExtras) 'includeExtras': 1,
    if (includeRelated) 'includeRelated': 1,
    if (includePopularLeaves) 'includePopularLeaves': 1,
    if (includeOnDeck) 'includeOnDeck': 1,
    if (includeReviews) 'includeReviews': 1,
    if (includeStations) 'includeStations': 1,
    if (includePreferences) 'includePreferences': 1,
    if (includeLoudnessRamps) 'includeLoudnessRamps': 1,
    if (includeBandwidths) 'includeBandwidths': 1,
    if (includeExternalMedia) 'includeExternalMedia': 1,
    if (checkFileAvailability) 'checkFileAvailability': 1,
    if (checkFiles) 'checkFiles': 1,
    if (asyncCheckFiles) 'asyncCheckFiles': 1,
    if (skipRefresh) 'skipRefresh': 1,
    if (asyncRefreshLocalMediaAgent) 'asyncRefreshLocalMediaAgent': 1,
    if (asyncRefreshAnalysis) 'asyncRefreshAnalysis': 1,
    if (asyncAugmentMetadata) 'asyncAugmentMetadata': 1,
    'augmentCount': ?augmentCount,
  };
}
