When a call fails, it throws a `PlexException` that says what went wrong. This page shows how to turn that into something useful for the user, and how to have the client try again by itself. It then covers two related subjects: cancelling a request that is no longer needed, and reading long lists page by page.

## Handling an error

Most apps need to tell only a few cases apart, and the exception has a question for each of them:

```dart
try {
  showLibrary(await plex.library.sections());
} on PlexException catch (e) {
  if (e.isCancelled) return; // your app stopped it, nothing went wrong
  if (e.isNetworkFailure) {
    showError('The server does not answer', onRetry: loadLibrary);
  } else if (e.isAuthError) {
    await handleRefusal(e); // see "When the token is refused" below
  } else if (e.isNotFound) {
    showError('This is no longer on the server');
  } else {
    showError('Something went wrong');
    log(e.toString());
  }
}
```

`isTransient` is a wider question than `isNetworkFailure`. It is also true when the server answers that it is overloaded or has failed, so it tells you whether trying later makes sense.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/types.svg" width="100%" alt="A table of the eleven types of PlexException. isNetworkFailure is true for connection and timeout, isTransient for those, for serverError and for a 429, isAuthError for auth: 401, 403 or 498. The other types answer no to all three."></picture>

`message` is written for developers, so put your own words on the screen. You can log the exception safely with `toString()`, which hides the tokens in the URL. Do not log `cause` and `body`, because they are kept as they arrived.

Calls that play or convert a video can fail in one more way. When `isPassRequired` is true, the server wants a Plex Pass to play away from home. The user is signed in correctly, so explain this instead of asking for the password.

### When the certificate is refused

A server with a certificate that is self-signed, expired or made for another name gives a network failure, like a server that is off. `isCertificateError` tells the two apart:

```dart
try {
  await plex.library.sections();
} on PlexException catch (e) {
  if (e.isCertificateError) {
    showError('The certificate of this server is not trusted');
  } else if (e.isNetworkFailure) {
    showError('The server does not answer');
  }
}
```

`isTransient` is true here as well, because the sign-in page of a public Wi-Fi causes the same error and goes away. So in a loop that keeps trying, look at `isCertificateError` first. The error is recognised with the default client. With an HTTP client of your own it can be `false`, and in a browser it always is. [Raw requests](https://pub.dev/documentation/dart_plex/latest/topics/Raw%20requests-topic.html) shows how to accept a certificate of your own.

### When something does not exist

A method that looks up one thing returns `null` when the server does not have it, so you do not need to catch anything:

```dart
final album = await plex.library.item(ratingKey: ratingKey);
if (album == null) showError('This album is no longer on the server');
```

Everywhere else a missing item is an exception with `isNotFound`. Lists that have no entries come back empty.

`subscriptions.get()` is a special case. For an id that it does not know, Plex answers 401, and you get an error with `isAuthError` and `isSessionRefused` though the token is good. Look for the recording rule in `subscriptions.list()` instead.

An argument that makes no sense, such as an empty id, throws an `ArgumentError` before anything is sent. That is a mistake in the code, so do not catch it. A token with a character that cannot be sent, such as a line break from a text field, gives an error of type `state`.

## When the token is refused

If you signed the user in with `useJwt`, the client renews its token when it is refused and repeats the request. Your app only hears about it when that did not help. `isSessionRefused` and `isForbidden` then tell two situations apart. `isAuthError` is true for both, and also when a token is missing and no request was refused:

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/auth.svg" width="100%" alt="isAuthError leads to two cases by statusCode. 401 or 498: the token is refused, useJwt retries once for its own JWT, and if it is still refused the person signs in again. 403: the token may be good, but this person may not do that."></picture>

A server can also have a token of its own, different from the one that `useJwt` renews. For that reason, connect again before you send the user to the sign-in page:

```dart
Future<void> handleRefusal(PlexException refusal) async {
  if (refusal.isForbidden) {
    return showError('Your account cannot do this');
  }
  try {
    final servers = await plex.account.fetchResources();
    final server =
        servers.where((s) => s.clientIdentifier == serverId).firstOrNull;
    if (servers.isEmpty) return showError('Try again in a moment');
    if (server == null) return showError('You no longer have access');
    await plex.connectToResource(server);
  } on PlexException catch (e) {
    if (e.isCancelled) return; // another server was chosen meanwhile
    if (e.isTransient) {
      showError('The server does not answer');
    } else if (e.isForbidden) {
      showError('Your account cannot do this');
    } else {
      showSignIn();
    }
  }
}
```

[Client and sign-in](https://pub.dev/documentation/dart_plex/latest/topics/Client%20and%20sign-in-topic.html) explains the two tokens and how to sign in.

## When the server is starting

After an update, a server may spend some minutes preparing its database. From version 1.43.6 it says so, and you can show the progress instead of an error:

```dart
Future<List<PlexLibrarySection>> sectionsWhenReady() async {
  while (true) {
    try {
      return await plex.library.sections();
    } on PlexException catch (e) {
      final maintenance = e.maintenance;
      if (maintenance == null) rethrow;
      showStarting(maintenance.status, maintenance.progress);
      await Future<void>.delayed(e.retryAfter ?? const Duration(seconds: 5));
    }
  }
}
```

`status` is a sentence in the language of the server, ready to show. The other fields may be missing, so allow for `null`.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/maint.svg" width="100%" alt="PlexException.maintenance, read from a 503 of a server that is starting: step 2 of 3, progress 42 on a scale from 0 to 100. state is genericStartup or databaseMigration, phase is migrating or optimizing, retryAfter says how long to wait."></picture>

## Trying again automatically

By default the client sends each request once. If your users are often on a poor connection, give it a retry policy:

```dart
final plex = PlexClient(
  credentials: credentials,
  retryPolicy: const PlexRetryPolicy(),
);
```

A request that fails is then sent up to three times, with a short wait in between. Your code sees an error only if the last attempt fails too.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/retry.svg" width="100%" alt="Three attempts of 100 ms on an axis in milliseconds: two fail, the third works, with waits of up to 300 and 600 ms between them. Below, the longest wait for each retry, doubled from 0.3 s up to 5 s, and which failures are sent again or not."></picture>

Only requests that read are repeated. If a call that changes something gets no answer, the server may have done it all the same, and sending it again could add a track twice. Three more requests are sent only once: a `GET` with `coalesce: false`, which may change something, one that was asked for before another user signed in, and one that failed on the certificate of the server.

`maxAttempts` changes the number of attempts, the first one included, and `maxDelay` the longest wait. When the server says how long to wait, the client follows it, up to `maxDelay`.

## Cancelling a request

A search that runs while the user types starts a request for every letter, and only the last one matters. Make the calls through `withCancelToken`, and cancel the token when the answer is no longer needed:

```dart
PlexCancelToken? searchToken;

Future<void> search(String text) async {
  searchToken?.cancel();
  final token = searchToken = PlexCancelToken();
  try {
    showResults(await plex.withCancelToken(token).search.hubs(query: text));
  } on PlexException catch (e) {
    if (!e.isCancelled) showError('The search failed');
  }
}
```

`withCancelToken` gives you the same client, with the same server and user, whose calls all stop when you cancel the token. It costs nothing to create, so you can have one for each page of your app and cancel it when the page closes. A cancelled token stays cancelled. Create a new one for the next request.

## Reading long lists

Some lists are too long to ask for at once. Methods such as `library.allByType()`, `library.albums()`, `playlists.list()` and `sessions.history()` therefore return one page, of 50 entries unless you pass another `size`. Those that read the contents of one thing, such as `library.children()` and `playlists.items()`, return everything unless you ask for a page.

For a list that loads while the user scrolls, ask for the next page yourself, one at a time:

```dart
final page = await plex.library.allByType(
  sectionId: music.id,
  type: PlexMetadataType.album,
  start: albums.length,
  size: 100,
);
albums.addAll(page.items);
final hasMore = albums.length < page.totalSize;
```

Always pass `size` together with `start`, because Plex ignores one without the other. Where `size` has no default, a `start` alone throws an `ArgumentError`.

Keep the pages of `allByType` to 1,000 rows. Version 1.43.6 still answers a larger one, but writes in its log that it will refuse it in the future.

### Going through the whole list

To read everything, for example to copy a library into a local database, let `PlexPaging` ask for the pages:

```dart
final pages = PlexPaging.pages(
  (start, size) async {
    final page = await plex.library.allByType(
      sectionId: music.id,
      type: PlexMetadataType.track,
      start: start,
      size: size,
    );
    return page.items;
  },
  pageSize: 500,
  prefetch: true,
);

await for (final tracks in pages) {
  await database.save(tracks);
}
```

Each page is requested as you get to it, so leaving the loop stops the requests. `limit` stops after a number of entries.

The default page has 100 rows. To read a whole list, ask for 500: each page costs a trip to the server and back. On a connection with a delay of 100 ms, 3,000 tracks took about 5.5 seconds in pages of 100 and about 2 in pages of 500.

With `prefetch: true` the next page is already on its way while you work on this one. It saves time only if your loop does some work between two pages, such as writing to a database. A loop that only collects the rows gains nothing from it.

With `atOnce: 2` or `atOnce: 3`, that many pages travel together, which helps such a loop too. On a server on the same machine, 15,000 tracks took 1.7 seconds one page at a time and 1.3 with 2 or 3. The server works harder for it: with 3 it used twice the processor time. More pages at once are not allowed, because Plex then becomes slower: with 6 the same list took 2.2 seconds.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/paging.svg" width="100%" alt="Three requests for 230 rows: start 0 and start 100 bring 100 rows each, start 200 brings 30, the last page. Below, on an axis in ms, three fetches of 100 and three works of 150 end at 750 ms, or at 550 ms with prefetch: true."></picture>

If you prefer single entries to pages, use `PlexPaging.items` with the same arguments.
