// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// What a transcode decision says and the transcodes it starts.
/// @docImport '../api/plex_streaming_api.dart';
library;

import '../parsing/plex_json.dart';
import '../plex_pass.dart';
import '../plex_vocabulary.dart';

/// Outcome of [PlexStreamingApi.decisionUniversal].
///
/// Plex returns `generalDecisionCode` inside `MediaContainer`. Per the
/// spec it is the *overall* decision and follows the convention
/// "1xxx = playback can succeed, 2xxx = a general error (such as
/// insufficient bandwidth), 3xxx = errors in direct play, 4xxx = errors
/// in transcodes" — so a successful transcode lives in the 1xxx range,
/// not 2xxx. The 1xxx code alone does not say *how* playback succeeds;
/// that is read from the sibling `directPlayDecisionCode` /
/// `transcodeDecisionCode` fields (same 1xxx-means-success convention),
/// which [PlexStreamingApi.decisionUniversal] preserves in [raw].
///
/// {@category Streaming}
final class PlexTranscodeDecision {
  /// The numeric `generalDecisionCode` from the response. Null when
  /// the response shape was unexpected.
  final int? code;

  /// The raw `MediaContainer` for fields not promoted here.
  final Map<String, Object?> raw;

  /// Wraps a transcode decision response with its numeric [code] and [raw] container.
  const PlexTranscodeDecision({required this.code, required this.raw});

  /// Reads a decision: a `MediaContainer`, or a `DecisionResult`.
  factory PlexTranscodeDecision.fromJson(Map<String, Object?> json) =>
      PlexTranscodeDecision(
        code: asInt(json['generalDecisionCode']),
        raw: json,
      );

  /// `true` when the decision call returned a success code (1xxx).
  /// `false` (and so unplayable) for 2xxx/3xxx/4xxx error bands.
  bool get isPlayable => code != null && code! >= 1000 && code! < 2000;

  /// `true` when Plex agreed to direct-play / direct-stream, i.e.
  /// playback succeeds and `directPlayDecisionCode` is in the 1xxx band.
  bool get isDirect {
    if (!isPlayable) return false;
    final dp = _subCode('directPlayDecisionCode');
    return dp != null && dp >= 1000 && dp < 2000;
  }

  /// `true` when Plex requires a transcoded session, i.e. playback
  /// succeeds, `transcodeDecisionCode` is in the 1xxx band, and it is
  /// not a direct-play decision.
  bool get isTranscode {
    if (!isPlayable || isDirect) return false;
    final tc = _subCode('transcodeDecisionCode');
    return tc != null && tc >= 1000 && tc < 2000;
  }

  int? _subCode(String key) => asInt(raw[key]);

  /// The general, transcode and direct-play texts, those present.
  Iterable<String> get _texts => [
    raw['generalDecisionText'],
    raw['transcodeDecisionText'],
    raw['directPlayDecisionText'],
  ].whereType<String>().where((t) => t.isNotEmpty);

  /// The decision's own words: `generalDecisionText`, else the transcode
  /// or direct-play text.
  String? get text => _texts.firstOrNull;

  /// Whether the decision refuses playback and its texts say a Plex Pass
  /// or Remote Watch Pass is required (a heuristic: see
  /// [PlexStreamingApi]).
  bool get isPassRequired => !isPlayable && mentionsPass(_texts.join(' '));
}

/// A started video transcode: the server's [decision] and the [url] to
/// play (see [PlexStreamingApi.startVideoTranscode]).
///
/// {@category Streaming}
final class PlexVideoTranscode {
  /// What the server decided for the session.
  final PlexTranscodeDecision decision;

  /// The `start` URL to hand to the player. Valid while [session] lives.
  final String url;

  /// The session id, for `pingUniversal` / `stopUniversal`.
  final String session;

  /// The protocol the URL speaks.
  final PlexStreamingProtocol protocol;

  /// Wraps a started transcode.
  const PlexVideoTranscode({
    required this.decision,
    required this.url,
    required this.session,
    required this.protocol,
  });
}

/// A started audio transcode: the server's [decision] and the [url] to
/// play (see [PlexStreamingApi.startAudioTranscode]).
///
/// {@category Streaming}
final class PlexAudioTranscode {
  /// What the server decided for the session.
  final PlexTranscodeDecision decision;

  /// The `start` URL to hand to the player. Valid while [session] lives.
  final String url;

  /// The session id, for `pingUniversal` / `stopUniversal`.
  final String session;

  /// Wraps a started transcode.
  const PlexAudioTranscode({
    required this.decision,
    required this.url,
    required this.session,
  });
}

/// Subtitles as a file of their own: the server's [decision] and the [url] to
/// read (see [PlexStreamingApi.startSubtitleTranscode]).
///
/// {@category Streaming}
final class PlexSubtitleTranscode {
  /// What the server decided for the session.
  final PlexTranscodeDecision decision;

  /// The address of the file.
  final String url;

  /// The session id, for `pingUniversal` / `stopUniversal`.
  final String session;

  /// Wraps a started transcode.
  const PlexSubtitleTranscode({
    required this.decision,
    required this.url,
    required this.session,
  });
}

/// A conversion the server is running (`/transcode/sessions`).
///
/// {@category Streaming}
final class PlexTranscodeSession {
  /// The session, as [PlexStreamingApi.stopUniversal] takes it.
  final String key;

  /// `hls`, `dash` or `http`.
  final String? protocol;

  /// The container it writes.
  final String? container;

  /// The codec it writes the picture in.
  final String? videoCodec;

  /// The codec it writes the sound in.
  final String? audioCodec;

  /// `copy` or `transcode`, for the picture.
  final String? videoDecision;

  /// `copy` or `transcode`, for the sound.
  final String? audioDecision;

  /// How much is ready, in percent.
  final double? progress;

  /// How many times faster than playback it goes.
  final double? speed;

  /// Whether it waits because it is far enough ahead.
  final bool throttled;

  /// Whether it is done.
  final bool complete;

  /// Whether it failed.
  final bool hasError;

  /// The entry as received.
  ///
  /// `null` unless `PlexClient.keepRaw` was on when it was read.
  final Map<String, Object?>? raw;

  /// Builds a conversion.
  const PlexTranscodeSession({
    required this.key,
    this.protocol,
    this.container,
    this.videoCodec,
    this.audioCodec,
    this.videoDecision,
    this.audioDecision,
    this.progress,
    this.speed,
    required this.throttled,
    required this.complete,
    required this.hasError,
    this.raw,
  });

  /// Parses one `TranscodeSession`.
  factory PlexTranscodeSession.fromJson(Map<String, Object?> json) =>
      PlexTranscodeSession(
        key: (asString(json['key']) ?? '').split('/').last,
        protocol: asString(json['protocol']),
        container: asString(json['container']),
        videoCodec: asString(json['videoCodec']),
        audioCodec: asString(json['audioCodec']),
        videoDecision: asString(json['videoDecision']),
        audioDecision: asString(json['audioDecision']),
        progress: asDouble(json['progress']),
        speed: asDouble(json['speed']),
        throttled: asBool(json['throttled']),
        complete: asBool(json['complete']),
        hasError: asBool(json['error']),
        raw: kept(json),
      );
}
