// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Stand-ins for the names of the app the snippets of the pages use,
/// for `test/doc_snippets_test.dart`. Never run.
library;

import 'dart:io';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;

late PlexClient plex;
late PlexCredentials credentials;
late http.Client myHttpClient;

late PlexMetadata track, album, artist, playlist, movie, episode, programme;
late PlexMetadata moved;
late PlexMetadata? previous;
late List<PlexMetadata> albums;
late PlexLibrarySection music, movies;
late PlexResource server;
late PlexTag genre;
late PlexHub hub;
late PlexDvr dvr;
late PlexMediaSubscription option;
late PlexSession session;
late PlexDeviceKey key;

late String username, password, url, path, oldToken, installationId;
late String ratingKey, sessionId, machineId, consumerId;
late String serverId, savedServerId, savedUri, savedToken;
late bool sessionIsGone;
late Map<String, Object?> savedSession;
late Directory musicFolder, movieFolder;
late List<String> savedKeys;
late List<int> certificate;

/// The app's own objects and functions, of any type.
late dynamic askPin,
    database,
    handle,
    handleRefusal,
    hasher,
    launchUrl,
    letUserChoose,
    letUserPick,
    library,
    loadLibrary,
    log,
    newUuid,
    nowPlaying,
    openBrowser,
    openServer,
    playVideo,
    player,
    reloadLibrary,
    removeFromScreen,
    saveSession,
    secureStorage,
    addRow,
    refresh,
    refreshToken,
    showCode,
    showDetails,
    showError,
    showHome,
    showImage,
    showKaraoke,
    showLibrary,
    showNoLyrics,
    showOffline,
    showProgress,
    showQualityChoice,
    showResults,
    showScan,
    showSignIn,
    showSkipButton,
    showStarting,
    showText,
    signInAgain,
    tryLater,
    userWantsToStop;
