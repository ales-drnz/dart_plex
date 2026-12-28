To play something from Plex, you ask this package for a URL and give it to your player. The package never downloads or plays the media itself, so it works with any player that can open a URL. This page helps you choose what to ask for, and then covers video, lyrics and volume.

## Original file or transcode

There are two ways to play an item. You can open the original file, or ask the server for a transcode, which is a copy converted to another format while it plays.

| | Original file | Transcode |
| :--- | :--- | :--- |
| Quality | As in the library | Lower, up to a limit you set |
| Data used | The full size of the file | Much less, if you set a low bitrate |
| Your player | Must support the format | Only needs AAC audio, or H.264 for video |
| Work for the server | None | It converts for as long as the user listens |
| Work for your app | None | It has to stop the session at the end |

Play the original whenever you can. Use a transcode on mobile data, on a slow connection, or when your player cannot open the format. Many apps let the user choose a quality for Wi-Fi and one for mobile data, and `plex.connectionKind` can help with the default: it tells you whether the server is on the same network (`local`), reached over the internet (`remote`), or through Plex's slower `relay`. It is `null` if you connected with a plain address.

## Playing the original file

```dart
final part = track.media.first.parts.first;

final (url, extension) = plex.streaming.directFileUrl(
  partKey: part.key!,
  download: false,
);
player.open(url);
```

The URL needs no request to the server, so you get it at once. `track` can come from most lists, because they include the file details. If `media` is empty, read the track again with `library.item`.

To save the file instead, leave `download` out and pass the URL to `downloadToFile`, described in [Events and downloads](https://pub.dev/documentation/dart_plex/latest/topics/Events%20and%20downloads-topic.html). Save the title and the cover with it: Plex removes the tags from MP3 files when it sends them.

## Playing a converted track

```dart
final sessionId = newUuid(); // a different one each time something plays

try {
  final transcode = await plex.streaming.startAudioTranscode(
    ratingKey: track.ratingKey,
    session: sessionId,
    maxAudioBitrateKbps: 128,
  );
  if (transcode.decision.isPlayable) {
    player.open(transcode.url);
  } else {
    showError(transcode.decision.text ?? 'The server cannot convert this track');
  }
} on PlexException {
  showError('The server cannot convert this track now');
}
```

The server first decides whether it can do the conversion, and the answer is in `decision`. If it is not playable, do not open the URL, because it will not work.

You choose the `session` id. The server uses it to recognise this playback, and you need it again to stop it. The bitrate limit goes up to 256 kbps with the default settings. To start from the middle of a track, pass `offsetSeconds`.

### Keeping the session alive and stopping it

A transcode occupies the server, so tell it when you have finished. Do this when the track ends, when the user skips it and when they leave the player:

```dart
await plex.streaming.stopUniversal(session: sessionId);
```

If you leave old sessions open, the server may ignore the bitrate limit of the next one.

The server also closes a session on its own after about two minutes without requests. While the track plays, the player keeps asking for data and nothing happens. While it is paused, send a sign of life every 30 seconds, and cancel the timer when the user resumes:

```dart
final timer = Timer.periodic(const Duration(seconds: 30), (_) async {
  try {
    await plex.streaming.pingUniversal(session: sessionId);
  } on PlexException catch (e) {
    if (e.isNotFound) sessionIsGone = true; // start a new one on resume
  }
});
```

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/transcode.svg" width="100%" alt="Messages between the app, the server and any player. startAudioTranscode() asks for the decision and gives a url, the player fetches start.m3u8 and the segments, the app sends pingUniversal() while it buffers and stopUniversal() at the end."></picture>

## Playing a video

Video works in the same way. You can limit the bitrate and the resolution:

```dart
final transcode = await plex.streaming.startVideoTranscode(
  ratingKey: movie.ratingKey,
  session: sessionId,
  maxVideoBitrateKbps: 8000,
  videoResolution: '1920x1080',
);
```

If part of the file already suits the player, the server copies it as it is and converts only the rest. Check the decision, and stop the session, as you do for music.

### More options

`PlexTranscodeOptions` holds the rest of what the server can do with a conversion, and `startAudioTranscode`, `startVideoTranscode` and `downloadQueue.add` take it:

```dart
final transcode = await plex.streaming.startVideoTranscode(
  ratingKey: movie.ratingKey,
  session: sessionId,
  maxVideoBitrateKbps: 8000,
  options: const PlexTranscodeOptions(
    audioChannels: 2,
    subtitles: PlexSubtitleMode.burn,
    subtitleSize: 120,
  ),
);
```

`burn` draws the subtitles into the picture, for a player that cannot show them. The [PlexTranscodeOptions](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexTranscodeOptions-class.html) reference says what each option does.

### Subtitles as a file

A player that draws subtitles itself needs them as text. Choose them with `library.setPartStreamSelection`, then ask for the format it reads:

```dart
final subtitles = await plex.streaming.startSubtitleTranscode(
  ratingKey: movie.ratingKey,
  session: '$sessionId-subtitles',
  format: 'webvtt',
);
await player.addSubtitles(subtitles.url);
```

The server reads the whole film to answer, so the first byte takes a while.

### Choosing the protocol

The stream normally arrives as HLS, which splits it into short segments that the player downloads one after the other. Players on phones and desktops support it, so you rarely have to change it. Use `PlexStreamingProtocol.dash` if your player works better with DASH, a similar format. For video there is also `http`, a single continuous stream, where the user cannot jump past the part already converted.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/protocols.svg" width="100%" alt="What each protocol gives. hls: start.m3u8 with mpegts. dash: start.mpd with mp4. http: start.mkv for video, an ArgumentError for music. The default codecs are aac and h264. directFileUrl() gives the file as it is, with no transcode."></picture>

### When a Plex Pass is needed

To watch video from outside the server's network, Plex asks for a subscription: a Plex Pass for the owner of the server, or a Remote Watch Pass for the viewer. Music does not need one. If the server refuses for this reason, explain it to the user, and do not sign them out, since their token is still good:

```dart
try {
  await playVideo(movie);
} on PlexException catch (e) {
  if (e.isPassRequired) {
    showError('Watching away from home needs a Plex Pass or Remote Watch Pass');
  } else {
    showError('The film cannot be played');
  }
}
```

Plex has no error code for this case, so the package recognises it from the text of the answer and may miss one. The complete answer is in `e.body`.

### Making the decision yourself

If you want the server to choose between the original and a transcode, or you need options that the two methods above do not have, call [decisionUniversal](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexStreamingApi/decisionUniversal.html) with your own parameters. The answer tells you which of the two it chose, and `text` has the reason in words when it refuses.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/decision.svg" width="100%" alt="The decision codes in four ranges: 1xxx playable, 2xxx a general error, 3xxx an error of direct play, 4xxx of the transcode, such as 4005, no conversion profile. Below, the getters isPlayable, isDirect, isTranscode and isPassRequired."></picture>

## Showing lyrics

Lyrics are one of the streams of a track, so read the full item first and look for them there:

```dart
final full = await plex.library.item(ratingKey: track.ratingKey);
final stream = full?.media.firstOrNull?.parts.firstOrNull?.streams
    .where((s) => s.isLyrics)
    .firstOrNull;

final key = stream?.key;
final lyrics = key == null ? null : await plex.streaming.lyrics(streamKey: key);

if (lyrics == null) {
  showNoLyrics();
} else if (lyrics.isSynced) {
  showKaraoke(lyrics.lines); // each line has a start time
} else {
  showText(lyrics.toPlainText());
}
```

In synced lyrics each line has a `start`, which you compare with the position of the player. Some files also have a time for every word, and then the line has `cues`. The package reads the file whatever its text encoding.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/lyrics.svg" width="100%" alt="Lyrics bytes are decoded by the first rule that fits: byte order mark, charset, strict UTF-8, Latin-1. With an offset of 500 ms the line stamped 12.00 shows at 11.5 s. On a 60 s axis the lines start at 11.5, 20 and 47.5 s."></picture>

## Playing every track at the same volume

Some albums are mastered louder than others. When Plex has analysed a track, it knows how much to raise or lower it so that they all sound alike. This is the gain, in decibels:

```dart
final full = await plex.library.item(ratingKey: track.ratingKey);
final audio = full?.audioStream;

final gain = audio?.gain;
if (gain != null) {
  player.volume = pow(10, gain / 20).toDouble();
}
```

Use `albumGain` when the user plays a whole album, so that its quiet tracks stay quieter than the others. If the gain is positive, compare it with `peak`, the loudest point of the track, because raising that above 1.0 distorts the sound.

The values describe the original file, but they are right for a transcode of it too.

To draw how loud the track is from start to end, `library.loudnessCurve` gives one value in decibels every 100 ms. Pass it the `id` of the audio stream.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/loudness.svg" width="100%" alt="The waveform of a track on a dB scale, before and after a gain of minus 6.5 dB: the peak goes from 0.98 to 0.46, that is a factor of 0.47. Below, the fields of PlexStream with their units: gain in dB, linear peak, loudness in LUFS, lra in LU."></picture>

## Keeping URLs private

The URLs on this page contain the user's token, because the player opens them without going through this package. Anyone who has one can use the server as that user, so do not write them to logs or crash reports.

Building a URL before the client is connected to a server throws a `PlexException`.
