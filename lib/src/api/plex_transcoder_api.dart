// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport '../plex_client.dart';
/// @docImport '../plex_exception.dart';
/// @docImport 'plex_images_api.dart';
/// @docImport 'plex_streaming_api.dart';
library;

import '../models/plex_transcode_models.dart';
import '../parsing/plex_parsing.dart';
import '../plex_connection.dart';
import '../plex_transcode_options.dart';
import '../plex_urls.dart';

/// `/photo/:/transcode` and `/{audio|video|photo}/:/transcode/...` —
/// universal transcode URL builders.
///
/// Wraps the `Transcoder` OpenAPI tag (4 operations not already
/// covered by [PlexStreamingApi] / [PlexImagesApi]). The audio /
/// video universal start URLs already live on [PlexStreamingApi];
/// this sub-API adds the subtitle transcode, the manual fallback
/// trigger, and the image transcoder URL builder.
///
/// {@category Streaming}
class PlexTranscoderApi {
  final PlexConnection _http;

  /// Construct from a [PlexConnection]. Typically obtained via [PlexClient.transcoder].
  PlexTranscoderApi(this._http);

  /// Build a `/photo/:/transcode` URL. [sourceUrl] is the relative
  /// image path (`/library/metadata/{id}/thumb/{ts}`) or an
  /// absolute URL.
  ///
  /// [chromaSubsampling] selects the chroma subsampling mode and must
  /// be one of the server's fixed integer values: `0`=4:1:1, `1`=4:2:0,
  /// `2`=4:2:2, `3`=4:4:4 (the server default is `3`=4:4:4); anything
  /// else throws an [ArgumentError].
  ///
  /// The URL carries the token: do not log it. Throws a `state`
  /// [PlexException] before [PlexClient.connect].
  ///
  /// [PlexImagesApi.transcodeUrl] is the short form, for a plain resize.
  String imageUrl({
    required String sourceUrl,
    int? width,
    int? height,
    int? quality,
    String? format,
    int? minSize,
    int? rotate,
    int? blur,
    int? saturation,
    int? opacity,
    int? chromaSubsampling,
    String? blendColor,
    String? background,
    bool? upscale,
  }) {
    if (chromaSubsampling != null &&
        (chromaSubsampling < 0 || chromaSubsampling > 3)) {
      throw ArgumentError.value(
        chromaSubsampling,
        'chromaSubsampling',
        'chromaSubsampling must be 0, 1, 2 or 3',
      );
    }
    return _http.signedUrl('/photo/:/transcode', {
      'url': sourceUrl,
      'width': ?width,
      'height': ?height,
      'quality': ?quality,
      'format': ?format,
      'minSize': ?minSize,
      'rotate': ?rotate,
      'blur': ?blur,
      'saturation': ?saturation,
      'opacity': ?opacity,
      'chromaSubsampling': ?chromaSubsampling,
      'blendColor': ?blendColor,
      'background': ?background,
      if (upscale != null) 'upscale': upscale ? '1' : '0',
    });
  }

  /// `POST /{transcodeType}/:/transcode/universal/fallback` —
  /// manually trigger a transcoder fallback (used when the player
  /// reports direct-play / direct-stream failed and wants the
  /// server to fall back to a full transcode).
  ///
  /// [transcodeType] is `'audio' | 'video' | 'photo'`. [session] is the
  /// session that failed, as given to `streaming.startVideoTranscode`:
  /// without it PMS 1.43.6 always answers 400. A 412 means that there is
  /// nothing to fall back to, and a 404 that there is no such session.
  Future<void> triggerFallback({
    required String transcodeType,
    String? session,
  }) async {
    await _http.request<void>(
      '/${seg(transcodeType)}/:/transcode/universal/fallback',
      method: 'POST',
      // The API document calls it `transcodeSessionId`, which PMS 1.43.6
      // does not read.
      queryParameters: {'session': ?session},
    );
  }

  /// `GET /transcode/sessions` — the conversions the server is running, for
  /// every client. [PlexStreamingApi.stopUniversal] takes the
  /// [PlexTranscodeSession.key] of one.
  Future<List<PlexTranscodeSession>> sessions() => _http.requestJson(
    '/transcode/sessions',
    itemsOf('TranscodeSession', PlexTranscodeSession.fromJson),
  );

  /// `GET /{transcodeType}/:/transcode/universal/subtitles` — URL of the
  /// subtitles of a transcode, from [params] of your own.
  ///
  /// [PlexStreamingApi.startSubtitleTranscode] writes the parameters, and asks
  /// for the decision that the server wants first. A key of [params] wins over
  /// [options].
  ///
  /// The URL carries the token: do not log it. Throws a `state`
  /// [PlexException] before [PlexClient.connect].
  String subtitlesUrl({
    required String transcodeType,
    Map<String, String> params = const {},
    PlexTranscodeOptions options = const PlexTranscodeOptions(),
  }) => _http.signedUrl(
    '/${seg(transcodeType)}/:/transcode/universal/subtitles',
    {...options.query, ...params},
  );
}
