`PlexClient` is your app's connection to Plex. This page takes you from creating it to a signed-in user and a connected server, and shows how to get back there without asking again the next time the app starts.

There are two steps, because Plex has two sides. The user signs in at plex.tv, which knows their account and the list of their servers. Your app then connects to one of those servers, and everything else in this package talks to that server.

## Creating the client

```dart
final plex = PlexClient(
  credentials: PlexCredentials(
    clientIdentifier: installationId,
    product: 'MyApp',
    version: '1.0.0',
    device: 'iPhone',
    deviceName: 'My iPhone',
    platform: 'iOS',
  ),
);
```

The credentials describe your app, not the user. Plex shows the names in the user's list of devices, so choose something they will recognise.

`clientIdentifier` is how Plex tells one installation from another. Create a UUID the first time the app runs, save it, and use the same one from then on. If it changes, the tokens that the user already has stop working. Keep it out of the backups of the phone: restored on a second one, both would be the same device for Plex.

### The local network on a phone

A server at home is on the local network, and phones ask the user before an app may reach it.

On iOS, say why your app needs it. The text appears when the system asks. Add it to `Info.plist`:

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>To play the music on your Plex server</string>
```

On Android, an app that targets SDK 37 or later declares this permission in the manifest, and requests it before it connects:

```xml
<uses-permission android:name="android.permission.ACCESS_LOCAL_NETWORK" />
```

Without the permission the server seems not to answer, and calls usually end with a `timeout`. An app that targets an earlier SDK needs only `INTERNET`.

## Signing in

The user signs in on a page of Plex, in the browser, so your app never sees the password. Your app opens that page and then asks plex.tv every second whether the user has finished.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/pin.svg" width="100%" alt="Messages between your app, clients.plex.tv and the browser. createJwtPin asks for a PIN, the browser opens app.plex.tv, and pollJwtPin asks about once a second: authToken is null twice, then the JWT. useJwt takes it, valid for 7 days."></picture>

```dart
Future<bool> signIn() async {
  final key = await PlexDeviceKey.generate();
  var pin = await plex.account.createJwtPin(key: key);
  await launchUrl(Uri.parse(plex.account.authAppUrl(pin)));

  while (!pin.isAuthenticated) {
    if (pin.isExpired) return false; // too late, offer to start again
    await Future<void>.delayed(const Duration(seconds: 1));
    try {
      pin = await plex.account.pollJwtPin(id: pin.id, key: key);
    } on PlexException catch (e) {
      if (!e.isTransient) rethrow; // a lost request is no reason to stop
    }
  }

  final session = PlexJwtSession(
    key: key,
    token: PlexJwt.parse(pin.authToken!),
    onChanged: saveSession,
  );
  await saveSession(session);
  await plex.useJwt(session);
  return true;
}
```

`launchUrl` comes from the `url_launcher` package. In a real app, stop the loop when the user leaves the screen.

The key belongs to this installation. plex.tv learns its public half when the PIN is created, and from then on your app can use the key to ask for a new token without the user. A session is the key together with the current token.

If plex.tv cannot match the key to the PIN, it gives a token of the older kind and no error. The `isJwt` of what `PlexJwt.parse` returns is then `false`. The token works and the user is signed in, but it is never renewed. If you see this, check that `createJwtPin` and `pollJwtPin` receive the same key.

### Staying signed in

The client does not save anything, so save the session yourself. It contains the private key, so it belongs somewhere safe such as the Keychain or the Android Keystore. Here `secureStorage` is the one of `flutter_secure_storage`:

```dart
Future<void> saveSession(PlexJwtSession session) => secureStorage.write(
  key: 'plex',
  value: jsonEncode(session.toJson()),
);
```

A token lasts one week. `useJwt` keeps it fresh while the app runs, and calls `onChanged` with every new one, which is why the code above passes `saveSession` there too.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/jwt.svg" width="100%" alt="Days left of a plex.tv token over 14 days. It falls from 7, is renewed at day 6.3 because less than one day is left, and again at day 10 after a 401 or a 498. Below, refreshJwt: GET /auth/nonce, a device JWT signed for 5 minutes, POST /auth/token."></picture>

At the next start, read the session back:

```dart
Future<void> restoreSession() async {
  final saved = await secureStorage.read(key: 'plex');
  if (saved == null) return showSignIn();

  try {
    final session = await PlexJwtSession.fromJson(
      jsonDecode(saved) as Map<String, Object?>,
      onChanged: saveSession,
    );
    await plex.useJwt(session);
    await openServer();
  } on PlexException catch (e) {
    if (e.isTransient) {
      showOffline(); // no answer, the session may still be good
    } else {
      showSignIn();
    }
  }
}
```

It does not matter if the app has been closed for months. An expired token can still be renewed, as long as plex.tv still knows the key.

The stream URLs that this package builds contain the token, so build one when the user presses play, not days before.

## Connecting to a server

`fetchResources()` lists the servers that the user can reach, both their own and those that others share with them. The list can be empty, also for a moment while a server is restarting, so do not forget a saved server because of it. Many people have one, but let the user choose if there are more, and remember the choice by its `clientIdentifier`:

```dart
Future<void> openServer() async {
  try {
    final servers = await plex.account.fetchResources();
    if (servers.isEmpty) return showError('No server can be reached now');
    final server =
        servers.where((s) => s.clientIdentifier == savedServerId).firstOrNull ??
        await letUserChoose(servers);

    await plex.connectToResource(server);
    showHome(await plex.library.sections());
  } on PlexException catch (e) {
    if (e.isCancelled) return; // another server was chosen meanwhile
    showError(
      e.isNetworkFailure
          ? 'The server does not answer'
          : 'The connection to the server failed',
    );
  }
}
```

A server usually has several addresses: one in the user's home, one on the internet, and sometimes a relay, a slower path through Plex. `connectToResource` tries them all at once and takes the best one that answers.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/race.svg" width="100%" alt="Four addresses probed together. Relay answers at 120 ms, remote https at 180 ms, remote http at 210 ms, local never. After a grace as long as the first answer, at 240 ms, rank 4 is taken. Below, the grace: at least 50 ms, at most 400 ms."></picture>

Afterwards `plex.connectionKind` tells you whether the address is local, remote or a relay. This matters for video, because playing it away from home can require a Plex Pass.

Each server also has a token of its own. `connectToResource` finds it and checks that the server accepts it, so there is nothing for you to pass. If you connect in another way, pass the `accessToken` of the server and never the token of the account, because servers do not accept a JWT yet.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/connect.svg" width="100%" alt="connectToResource as messages between the app, the server and plex.tv. findConnection asks /identity, GET / checks the token of the resource and gets a 401. Only then account.devices() brings any other token, and GET / is sent again with it."></picture>

If the connection fails, the client stays on the server it had before. To change server, call `connectToResource` with another one. The user stays signed in. If the call before is still trying, it ends with `isCancelled`, which you can ignore. A client talks to one server at a time, so create a second client with the same credentials if you need two at once.

### Opening the app again faster

`connectToResource` needs the list from plex.tv and tries every address. When the app starts, first try the address that worked the last time. Save `plex.baseUrl` and `plex.token` after each connection, in the same safe place as the session:

```dart
Future<void> reopenServer() async {
  try {
    plex.connect(savedUri, accessToken: savedToken);
    final server = await plex.server.info().timeout(
      const Duration(seconds: 2),
    );
    if (server.machineIdentifier == savedServerId) return;
  } on Exception {
    // Another network, an old token, or the server is off.
  }
  await openServer();
}
```

Call it after `useJwt`, in the place of `openServer`. `info` checks the address and the token with one request. Do this only with an address that starts with `https`. An `http` one can belong to another machine on another network, which would then receive the token.

The first screen of an app often asks for several things at once, and each opens a connection of its own. If you have a moment before it, open them early:

```dart
await Future.wait([
  for (var i = 0; i < 3; i++)
    plex.request<Object?>('/identity', coalesce: false),
]);
```

Without `coalesce: false`, equal requests are sent once and open one connection. A connection that nobody uses closes after 15 seconds.

### When the address stops working

The client stays on the address it picked. If the user leaves home with the app open, the local address no longer answers, and calls fail with an error whose `isNetworkFailure` is true. Connect again to find the address that works now:

```dart
Future<T> withReconnect<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on PlexException catch (e) {
    if (!e.isNetworkFailure) rethrow;
    await plex.connectToResource(server);
    return call();
  }
}

final sections = await withReconnect(plex.library.sections);
```

Here `server` is the one from `fetchResources()`, so keep it. Use this for calls that read. A call that changes something may have reached the server even though the answer was lost, and would then be made twice.

### Choosing the address yourself

If the user types an address, use `connect`. It must start with `http://` or `https://`:

```dart
plex.connect('http://192.168.1.20:32400', accessToken: server.accessToken);
if (!await plex.server.ping()) showError('Nothing answers at this address');
```

`server` is the entry of `fetchResources()` for that machine, whose token you still need. `connect` only stores the address, so `ping` is there to try it. It is `true` only when a Plex server answers there. You can also show the known addresses of a server. `server.rankedConnections()` returns them with the best first, and `plex.connectTo(connection, accessToken: server.accessToken)` uses the one you pick.

A server behind a proxy often answers on `http` only to send its visitors to `https`. Calls that read follow the redirect, so `ping` is true, but every call that changes something then fails. Ask where the answer came from, and connect there:

```dart
Future<void> followRedirect() async {
  const path = '/identity';
  final answer = await plex.get<Object?>(path);
  final landed = '${answer.finalUri}';
  final sameHost = answer.finalUri.host == answer.uri.host;
  if (sameHost && landed.endsWith(path)) {
    plex.connect(landed.substring(0, landed.length - path.length));
  }
}
```

If the new address has another host name, this leaves the client where it is. Ask the user before you connect there, because the next call sends the token to it.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/rank.svg" width="100%" alt="A table of twelve ranks. Local addresses have 0 to 3, remote ones 4 to 7, relay ones 8 to 11. In each row https comes before http and IPv4 before IPv6, so local https over IPv4 is 0, the best. The formula of the rank is below."></picture>

## Signing out

```dart
try {
  await plex.account.signOut();
} on PlexException {
  // Offline: the user still wants to leave.
}
plex.disconnect();
await secureStorage.delete(key: 'plex');
```

The first call tells plex.tv, which then stops accepting the token. `disconnect` makes the client forget the user and the server, and you can use the same client for the next sign-in.

## The user's account

`currentUser()` returns the profile, for a settings page or to know whether the account has a Plex Pass:

```dart
final me = await plex.account.currentUser();
print('${me.username}, Plex Pass: ${me.hasPlexPass}');
```

### Switching user in a Plex Home

A Plex Home is a family that shares one account, each with their own profile and sometimes a PIN. To offer the choice, list the members and switch to one:

```dart
final members = await plex.account.homeUsers();
final member = await letUserPick(members);

final user = await plex.account.switchHomeUser(
  userId: member.id,
  pin: member.protected ? await askPin() : null,
);
plex.setAccountToken(user.authToken);
await openServer();
```

Connecting again is necessary, because the servers come with tokens for the new user. The session you saved is still the one of the person who signed in, so the app goes back to them at the next start.

The answer to a call can arrive after the change, and still belongs to the user who made it. A call that fails is not sent again as the new user. Give the calls of each user a token to cancel, so that nothing of the old one reaches the screen:

```dart
var userToken = PlexCancelToken();

Future<void> changeUser(String? authToken) async {
  userToken.cancel(); // drop what the previous user asked for
  userToken = PlexCancelToken();
  plex.setAccountToken(authToken);
  await openServer();
}

final recent = await plex.withCancelToken(userToken).library.recentlyAdded();
```

### The watchlist

The watchlist is kept on plex.tv, not on a server:

```dart
final page = await plex.account.watchlist(type: PlexMetadataType.movie);

await plex.account.removeFromWatchlist(
  ratingKey: PlexAccountApi.discoverKeyOf(page.items.first.guid!),
);
```

The titles in it have ids of their own, which are not those of your server. `discoverKeyOf` gets the right one from the `guid`, for `addToWatchlist` too.

The [PlexAccountApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexAccountApi-class.html) reference has the remaining calls, such as the people that the user shares servers with.

## Timeouts, retries and other options

The client allows 15 seconds to connect and 30 for the reply. Once data is arriving, it gives up only if nothing comes for 30 seconds, so a large download is not cut off for being slow.

You can change these when you create the client. The other options worth knowing are:

| Option | Default | Change it when |
| :--- | :--- | :--- |
| `connectTimeout` | 15 s | You want to know sooner that a server is off |
| `receiveTimeout` | 30 s | Your server needs longer for heavy requests |
| `retryPolicy` | no retries | Your users are often on a poor connection |
| `maxConnectionsPerHost` | no limit | You load many covers at once. About 16 works well |

[Errors and paging](https://pub.dev/documentation/dart_plex/latest/topics/Errors%20and%20paging-topic.html) explains how retries work. The [PlexClient](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexClient/PlexClient.html) reference has the complete list.

### Using your own HTTP client

The package sends its requests through `package:http`, so you can pass any client that works with it. On phones, the native ones from `cronet_http` and `cupertino_http` add HTTP/2 and follow the proxy settings of the system. The options that concern connections, `maxConnectionsPerHost` among them, then belong to your client.

Many servers at home have only an `http` address, and these native clients follow the rules of the system, which can refuse it. The call then fails as if the server were off. Allow such addresses in your app: on Android with `cleartextTrafficPermitted` in the network security configuration, on iOS and macOS with `NSAllowsLocalNetworking` under `NSAppTransportSecurity` in `Info.plist`.

[Raw requests](https://pub.dev/documentation/dart_plex/latest/topics/Raw%20requests-topic.html) shows how to trust a certificate of your own and how to test your app without a server.

```dart
final plex = PlexClient(credentials: credentials, httpClient: myHttpClient);
```

## Closing the client

```dart
plex.close();
```

Call it when you no longer need Plex. If you passed your own `httpClient`, close that one yourself.

## Other ways to sign in

The browser sign-in above is the one to use in a new app. These are for the cases where it does not fit.

### A TV without a browser

Ask for a short code and show it. The user types it at `plex.tv/link` on their phone:

```dart
var pin = await plex.account.createJwtPin(key: key, strong: false);
showCode(pin.code);
```

The rest, from the loop on, stays the same.

### User name and password

```dart
final user = await plex.account.signInWithPassword(
  username: username,
  password: password,
);
plex.setToken(user.authToken);
```

This does not work for accounts with two-factor authentication. The token has no expiry date and is not renewed: save it, and pass it to `setToken` at the next start.

### A PIN without a key

`createPin()` and `pollPin()` work like the two calls you have seen, without a key, and give you the same kind of token as a password does. They are there for apps that already use them.

### Moving an app to the new sign-in

If your users already have one of those older tokens, they do not need to sign in again. Register a key with it once:

```dart
final key = await PlexDeviceKey.generate();
await plex.account.registerJwtKey(key: key, token: oldToken);

await plex.useJwt(PlexJwtSession(key: key, onChanged: saveSession));
```

`useJwt` asks for the first token at once, and `saveSession` receives it. If the client was already using the old token, call `plex.setToken(null)` before `useJwt`, and connect to the server again with `connectToResource`. From there on the app works as described above. According to Plex, the old token then stops working, so delete it.

### Renewing tokens in your own way

If your tokens come from somewhere else, such as your own backend, set `plex.tokenRenewer`. The client calls it when a token is refused and repeats the request with the one you return. The [tokenRenewer](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexClient/tokenRenewer.html) reference has the details.
