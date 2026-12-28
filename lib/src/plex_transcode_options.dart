// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// @docImport 'api/plex_download_queue_api.dart';
/// @docImport 'api/plex_streaming_api.dart';
/// @docImport 'api/plex_transcoder_api.dart';
library;

import 'plex_vocabulary.dart';

/// The finer settings of a conversion, for the methods that start one:
/// [PlexStreamingApi.startVideoTranscode],
/// [PlexStreamingApi.startAudioTranscode],
/// [PlexStreamingApi.decisionUniversal], [PlexTranscoderApi.subtitlesUrl]
/// and [PlexDownloadQueueApi.add].
///
/// ```dart
/// final film = await plex.streaming.startVideoTranscode(
///   ratingKey: ratingKey,
///   session: 'phone-1',
///   options: const PlexTranscodeOptions(
///     videoBitrateKbps: 4000,
///     audioChannels: 2,
///     subtitles: PlexSubtitleMode.burn,
///     subtitleSize: 150,
///   ),
/// );
/// ```
///
/// A field left `null` leaves the choice to the server. A parameter of the
/// method wins over the field of the same name here, and `params` over both.
///
/// What a player can take is not said here but in the client profile, which
/// the `start` methods write from their codecs.
///
/// {@category Streaming}
final class PlexTranscodeOptions {
  /// `true` lets the server answer that the file can play as it is, which
  /// needs a client profile that says the player takes it.
  final bool? directPlay;

  /// `true` lets the server copy the picture and the sound it need not
  /// convert into a new container. `false` converts both.
  final bool? directStream;

  /// As [directStream], for the sound alone.
  final bool? directStreamAudio;

  /// `true` says that the player chose the version and the streams itself,
  /// so the server judges that choice and makes none of its own. The answer
  /// then says that a file plays directly where it can.
  final bool? hasMediaDecisionEngine;

  /// The bitrate to convert the picture to, in kbps. The server lowers the
  /// resolution to match.
  final int? videoBitrateKbps;

  /// The most bandwidth a moment of the film may take, in kbps.
  final int? peakBitrateKbps;

  /// The quality of the picture, from 0 to 99. A low one also lowers the
  /// bitrate of the sound.
  final int? videoQuality;

  /// The greatest size of the picture, such as `1280x720`.
  final String? videoResolution;

  /// `true` keeps [videoResolution] as it is for a film taller than it is
  /// wide. Otherwise the server swaps the two numbers.
  final bool? disableResolutionRotation;

  /// The greatest size of a photo, such as `1920x1080`.
  final String? photoResolution;

  /// `true` lets the server change the quality while it plays, to follow the
  /// network. It needs a player that reports its buffer, as
  /// `playback.timeline` can.
  final bool? autoAdjustQuality;

  /// The bitrate to convert music to, in kbps.
  final int? musicBitrateKbps;

  /// How many channels the sound may have at most.
  final int? audioChannels;

  /// How loud converted sound is, in percent: `200` is twice as loud.
  final int? audioBoost;

  /// `true` brings every item to the same loudness. Only for sound that the
  /// server has analysed.
  final bool? normalizeLoudness;

  /// `true` makes the voices stand out. Only for items whose voices the
  /// server has analysed.
  final bool? boostDialog;

  /// How the selected subtitles travel.
  final PlexSubtitleMode? subtitles;

  /// What to do with styled subtitles, such as ASS, that the player cannot
  /// draw.
  final PlexAdvancedSubtitleMode? advancedSubtitles;

  /// The size of subtitles drawn on the picture, in percent.
  final int? subtitleSize;

  /// `true` applies the timing that the server worked out for the subtitles
  /// from the voices.
  final bool? autoAdjustSubtitle;

  /// Where the player is. The administrator can set a different bitrate
  /// limit for each.
  final PlexNetworkLocation? location;

  /// How much the player can hold, in kB. The server sends no further ahead.
  final int? mediaBufferSizeKb;

  /// How long each segment of an HLS or DASH stream is.
  final int? secondsPerSegment;

  /// Settings to add to a conversion; every one is optional.
  const PlexTranscodeOptions({
    this.directPlay,
    this.directStream,
    this.directStreamAudio,
    this.hasMediaDecisionEngine,
    this.videoBitrateKbps,
    this.peakBitrateKbps,
    this.videoQuality,
    this.videoResolution,
    this.disableResolutionRotation,
    this.photoResolution,
    this.autoAdjustQuality,
    this.musicBitrateKbps,
    this.audioChannels,
    this.audioBoost,
    this.normalizeLoudness,
    this.boostDialog,
    this.subtitles,
    this.advancedSubtitles,
    this.subtitleSize,
    this.autoAdjustSubtitle,
    this.location,
    this.mediaBufferSizeKb,
    this.secondsPerSegment,
  });
}

/// What [PlexTranscodeOptions] sends. Not exported.
extension PlexTranscodeOptionsQuery on PlexTranscodeOptions {
  /// The fields that are set, as the server names them.
  Map<String, String> get query => {
    for (final MapEntry(:key, :value) in <String, Object?>{
      'directPlay': directPlay,
      'directStream': directStream,
      'directStreamAudio': directStreamAudio,
      'hasMDE': hasMediaDecisionEngine,
      'videoBitrate': videoBitrateKbps,
      'peakBitrate': peakBitrateKbps,
      'videoQuality': videoQuality,
      'videoResolution': videoResolution,
      'disableResolutionRotation': disableResolutionRotation,
      'photoResolution': photoResolution,
      'autoAdjustQuality': autoAdjustQuality,
      'musicBitrate': musicBitrateKbps,
      'audioChannelCount': audioChannels,
      'audioBoost': audioBoost,
      'normalizeLoudness': normalizeLoudness,
      'boostDialog': boostDialog,
      'subtitles': subtitles?.wire,
      'advancedSubtitles': advancedSubtitles?.wire,
      'subtitleSize': subtitleSize,
      'autoAdjustSubtitle': autoAdjustSubtitle,
      'location': location?.wire,
      'mediaBufferSize': mediaBufferSizeKb,
      'secondsPerSegment': secondsPerSegment,
    }.entries)
      if (value != null)
        key: switch (value) {
          // Not `true` and `false`: compiled to wasm, an int then never gets
          // past them (Dart 3.14).
          final bool on => on ? '1' : '0',
          _ => '$value',
        },
  };
}
