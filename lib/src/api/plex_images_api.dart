// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
library;

import 'dart:typed_data';

import '../plex_connection.dart';
import '../plex_error_type.dart';
import '../plex_exception.dart';
import '../plex_urls.dart';
import '../plex_vocabulary.dart';

/// Build & fetch artwork URLs through the server's image transcoder
/// (`/photo/:/transcode`).
///
/// Plex requires you to ask the server to resize the image — it WILL
/// serve the raw URL too, but the resulting bytes can be 4MB PNGs.
///
/// {@category Images and hubs}
class PlexImagesApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.images].
  PlexImagesApi(this._http);

  /// Build a transcoded image URL.
  ///
  /// [sourcePath] is the relative artwork path you saw in metadata —
  /// typically `/library/metadata/{ratingKey}/thumb/{timestamp}` (just
  /// pass `PlexMetadata.thumb` verbatim). A playlist has
  /// `PlexMetadata.composite` instead.
  ///
  /// `width` / `height` cap the output dimensions; 500 × 500 by default,
  /// what most music apps cache. The bytes depend on the artwork as much
  /// as on the size.
  ///
  /// [format] asks for another encoding; without it PMS sends a JPEG.
  /// [PlexImageFormat.webp] is about a fifth of the JPEG at the same size
  /// (a 1000-px cover on PMS 1.43.2: 2 234 against 12 005 bytes). An
  /// `Accept: image/webp` header does not do this; only the parameter
  /// does.
  ///
  /// The URL carries the token: do not log it. Throws a `state`
  /// [PlexException] before [PlexClient.connect].
  String transcodeUrl({
    required String sourcePath,
    int width = 500,
    int height = 500,
    int minSize = 1,
    bool upscale = false,
    PlexImageFormat? format,
  }) => _http.signedUrl('/photo/:/transcode', {
    'width': width,
    'height': height,
    'minSize': minSize,
    'upscale': upscale ? '1' : '0',
    'url': sourcePath,
    'format': ?format,
  });

  /// Fetch artwork bytes directly. Returns null on `404`.
  ///
  /// [format] as in [transcodeUrl].
  Future<Uint8List?> fetch({
    required String sourcePath,
    int width = 500,
    int height = 500,
    PlexImageFormat? format,
  }) async {
    final url = transcodeUrl(
      sourcePath: sourcePath,
      width: width,
      height: height,
      format: format,
    );
    try {
      final res = await _http.requestBytes(url);
      final body = res.data;
      if (body == null || body.isEmpty) return null;
      return body;
    } on PlexException catch (e) {
      if (e.type == PlexErrorType.notFound) return null;
      rethrow;
    }
  }
}
