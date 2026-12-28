// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'api/plex_library_api.dart';
library;

/// Changes to the fields and tags of items, written the way the server reads
/// them. Pass [toArgs] to [PlexLibraryApi.updateSectionItems].
///
/// [PlexLibraryApi.editItem] reads them too, but treats tags in another way:
/// there [addTags] replaces the tags of that kind, and [removeTags] takes all
/// of them off.
///
/// ```dart
/// await plex.library.updateSectionItems(
///   sectionId: sectionId,
///   type: PlexMetadataType.album.value,
///   ratingKeys: selected,
///   changes: const PlexItemChanges(
///     fields: {'studio': 'Blue Note'},
///     addTags: {'genre': ['Jazz']},
///     removeTags: {'genre': ['Unknown']},
///   ).toArgs(),
/// );
/// ```
///
/// {@category Library}
final class PlexItemChanges {
  /// The new value of each field, by its name: `title`, `titleSort`,
  /// `summary`, `studio`, `year`, …
  ///
  /// Be careful with `title` on several albums or artists at once: the server
  /// can merge those that end up with the same title and the same artist.
  final Map<String, Object?> fields;

  /// Fields the server must not change again when it refreshes the metadata.
  final Set<String> lock;

  /// Fields the server may change again.
  final Set<String> unlock;

  /// Tags to add, by their kind: `genre`, `mood`, `style`, `label`,
  /// `collection`, …
  final Map<String, List<String>> addTags;

  /// Tags to take off, by their kind.
  final Map<String, List<String>> removeTags;

  /// Kinds of tag to take off altogether.
  final Set<String> clearTags;

  /// Moves albums, or tracks together with [albumTitle] or [albumId], under
  /// the artist of this name. The server makes one when there is none.
  final String? artistTitle;

  /// As [artistTitle], by rating key.
  final String? artistId;

  /// Moves tracks into the album of this title, under [artistTitle] or
  /// [artistId]. The server makes one when there is none.
  final String? albumTitle;

  /// As [albumTitle], by rating key.
  final String? albumId;

  /// The changes to make; every one is optional.
  const PlexItemChanges({
    this.fields = const {},
    this.lock = const {},
    this.unlock = const {},
    this.addTags = const {},
    this.removeTags = const {},
    this.clearTags = const {},
    this.artistTitle,
    this.artistId,
    this.albumTitle,
    this.albumId,
  });

  /// The query parameters that ask for these changes.
  Map<String, Object?> toArgs() => {
    for (final MapEntry(:key, :value) in fields.entries)
      '$key.value': value ?? '',
    for (final field in unlock) '$field.locked': 0,
    for (final field in lock) '$field.locked': 1,
    for (final MapEntry(:key, :value) in addTags.entries)
      for (final (i, tag) in value.indexed) '$key[$i].tag.tag': tag,
    for (final MapEntry(:key, :value) in removeTags.entries)
      // The server cuts the list at each comma, then decodes each tag.
      if (value.isNotEmpty)
        '$key[].tag.tag-': value.map(Uri.encodeComponent).join(','),
    for (final kind in clearTags) '$kind[].tag': '',
    'artist.title.value': ?artistTitle,
    'artist.title.id': ?artistId,
    'album.title.value': ?albumTitle,
    'album.title.id': ?albumId,
  };
}
