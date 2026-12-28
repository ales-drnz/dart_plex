// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

library;

import '../parsing/plex_json.dart';
import 'plex_library_models.dart';
import 'plex_metadata_models.dart';

// ---------------------------------------------------------------------------
// Hubs (used by /hubs and /hubs/search)
// ---------------------------------------------------------------------------

/// One `<Hub>` entry from `/hubs` or `/hubs/search` — a titled, optionally
/// paginated bucket of [PlexMetadata] items grouped by Plex.
///
/// {@category Images and hubs}
final class PlexHub {
  /// Relative URL to fetch the full contents of this hub (e.g.
  /// `/hubs/sections/home/onDeck`). This is the field to use for
  /// fetching or paginating a hub's contents.
  final String key;

  /// Optional re-fetch key for the *exact* content currently displayed.
  /// Important when the hub is random — re-requesting [key] may yield
  /// different results, whereas [hubKey] reproduces the same slice. Often
  /// absent, in which case it is the empty string.
  final String hubKey;

  /// Stable hub identifier (e.g. `home.continue`, `music.recent.played`).
  final String hubIdentifier;

  /// Display title of the hub.
  final String title;

  /// Optional sub-type, e.g. `clip`, `mixed`, `movie`.
  final String? type;

  /// Number of items returned in this slice.
  final int size;

  /// True when more items exist beyond what's in [items].
  final bool more;

  /// Items in this hub slice.
  final List<PlexMetadata> items;

  /// Full raw JSON for fields not lifted above.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Creates a hub record; [type] is optional.
  const PlexHub({
    required this.key,
    required this.hubKey,
    required this.hubIdentifier,
    required this.title,
    required this.size,
    required this.more,
    required this.items,
    this.raw,
    this.type,
  });

  /// Parses one `<Hub>` entry from `/hubs` or `/hubs/search`, or from
  /// `/hubs/sections/{id}/manage`, which names the id `identifier`.
  factory PlexHub.fromJson(Map<String, Object?> json) => PlexHub(
    key: asString(json['key']) ?? '',
    hubKey: asString(json['hubKey']) ?? '',
    hubIdentifier:
        asString(json['hubIdentifier']) ?? asString(json['identifier']) ?? '',
    title: asString(json['title']) ?? '',
    type: asString(json['type']),
    size: asInt(json['size']) ?? 0,
    more: asBool(json['more']),
    items: asObjectList(json['Metadata'], PlexMetadata.fromJson),
    raw: kept(json),
  );

  @override
  String toString() => 'PlexHub($hubIdentifier, $title, ${items.length} items)';
}

/// One result of `search.library`, with how well it matches.
///
/// {@category Search}
final class PlexSearchResult {
  /// How well it matches, up to 1.
  final double? score;

  /// The item that was found; `null` when a [tag] was.
  final PlexMetadata? item;

  /// The person, the genre or another tag that was found; `null` when an
  /// [item] was. List what has it with `PlexFilter.of`.
  final PlexTag? tag;

  /// Builds a result.
  const PlexSearchResult({this.item, this.tag, this.score});

  /// Parses one `SearchResult`.
  factory PlexSearchResult.fromJson(Map<String, Object?> json) =>
      PlexSearchResult(
        score: asDouble(json['score']),
        item: switch (asObject(json['Metadata'])) {
          final item? => PlexMetadata.fromJson(item),
          null => null,
        },
        tag: switch (asObject(json['Directory'])) {
          final tag? => PlexTag.fromJson(tag),
          null => null,
        },
      );
}
