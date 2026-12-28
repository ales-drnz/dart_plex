// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'api/plex_collections_api.dart';
/// @docImport 'api/plex_library_api.dart';
library;

import 'plex_vocabulary.dart';

/// The look of a cover the server makes from the covers of several items,
/// for [PlexLibraryApi.sectionCompositeImageUrl] and
/// [PlexCollectionsApi.compositeImageUrl].
///
/// A field left `null` keeps what the server does by itself: two rows of two
/// covers in a JPEG of 512 by 512.
///
/// {@category Images and hubs}
final class PlexCompositeOptions {
  /// The width of the picture, in pixels.
  final int? width;

  /// The height of the picture, in pixels.
  final int? height;

  /// How many rows of covers.
  final int? rows;

  /// How many covers in a row.
  final int? columns;

  /// The width of the space between the covers, in pixels.
  final int? border;

  /// The format of the picture: [PlexImageFormat.jpeg] or
  /// [PlexImageFormat.png].
  final PlexImageFormat? format;

  /// Which part of a cover stays when it does not fit: `center` or `top`.
  final String? crop;

  /// `false` leaves a gap where there are not enough covers. Otherwise the
  /// server uses some of them twice.
  final bool? repeat;

  /// The kind of picture to take from each item: `thumb`, `art` or `banner`.
  final String? media;

  /// The look of a composite cover; every field is optional.
  const PlexCompositeOptions({
    this.width,
    this.height,
    this.rows,
    this.columns,
    this.border,
    this.format,
    this.crop,
    this.repeat,
    this.media,
  });
}

/// What [PlexCompositeOptions] sends. Not exported.
///
/// The document nests these under `composite`, but PMS 1.43.6 reads them by
/// their own names and ignores `composite[width]`. It also ignores two more
/// that the document lists, `type` and `backgroundColor`.
extension PlexCompositeOptionsQuery on PlexCompositeOptions {
  /// The fields that are set.
  Map<String, Object?> get query => {
    'width': ?width,
    'height': ?height,
    'rows': ?rows,
    'cols': ?columns,
    'border': ?border,
    'format': ?format,
    'crop': ?crop,
    if (repeat != null) 'repeat': repeat! ? 1 : 0,
    'media': ?media,
  };
}
