The package has a method for nearly everything the server can do. When it does not have the one you need, you can send the request yourself and still use the same client. This page shows how, and how to read a value that the server sends but the models leave out. At the end you find how to trust a certificate of your own and how to test your app without a server.

## Sending a request

```dart
final response = await plex.request<Map<String, Object?>>(
  '/library/sections/${music.id}/all',
  queryParameters: {
    'type': 9,
    'X-Plex-Container-Start': 0,
    'X-Plex-Container-Size': 50,
  },
);

final container = response.data?['MediaContainer'] as Map<String, Object?>?;
print('${container?['totalSize']} albums');
```

The type in angle brackets is what you expect in `data`. A JSON object becomes a map, and nearly every answer of Plex is an object with a `MediaContainer` inside. If the answer has another type, the call throws a `PlexException`.

You do not have to add headers or the token. A raw request goes through the same path as every other call, and fails with the same exceptions:

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/adds.svg" width="100%" alt="Six things a raw request still gets: the X-Plex headers, the token, one renewal after a 401 or 498, retries, joined GETs and PlexException. The token goes to your server and to plex.tv with its subdomains, never to any other host."></picture>

To change something on the server, use `post`, `put` or `delete`:

```dart
await plex.put<void>(
  '/:/prefs',
  queryParameters: {'FriendlyName': 'Living room'},
);
```

If two parts of your app send the same GET at the same time, the client sends it once and gives both the answer. Some endpoints of Plex do something on the server even though they are called with GET. For those, pass `coalesce: false` to `request`, so that each call is really sent. A retry policy does not repeat them.

## Downloading bytes

Two more methods are for content that is not JSON. `requestBytes` loads all of it into memory, which is fine for an image:

```dart
final cover = await plex.requestBytes(track.thumb!, absoluteUrl: false);
showImage(cover.data!);
```

`requestStream` gives you the content piece by piece, for something large that you want to process as it arrives:

```dart
final response = await plex.requestStream(url);
await for (final chunk in response.stream) {
  hasher.add(chunk);
}
```

Always listen to the stream, even if you find that you do not want it. The connection stays open until you do, or until you cancel the subscription. To save a file, use `downloadToFile` from [Events and downloads](https://pub.dev/documentation/dart_plex/latest/topics/Events%20and%20downloads-topic.html) instead, which takes care of this.

Mind the first argument. `request` expects a path on your server, while these two expect a full URL, unless you pass `absoluteUrl: false` as in the first example.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/forms.svg" width="100%" alt="request&lt;T&gt;() takes a path of the server and returns a PlexResponse, requestBytes() a full url and the whole body, requestStream() a full url and the body as it comes. get, post, put and delete are request&lt;T&gt;() with the method already set."></picture>

### Requests to other servers

With a full URL you can reach any address. The token is not sent to servers that are not yours, so a cover on some other site does not learn who the user is. If a request needs it there, add it yourself:

```dart
final response = await plex.request<Map<String, Object?>>(
  'https://plex-proxy.example.com/library/sections',
  absoluteUrl: true,
  extraHeaders: {'X-Plex-Token': plex.token!},
);
```

`extraHeaders` can also replace the headers that the client sends. An empty value removes one.

## How long a request can take

A raw request has the time limits of the client, which you set when you create it:

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/waits.svg" width="100%" alt="Three requests on an axis of 60 s. A server that is not reached times out at 15 s, one that never answers at 45 s, 15 plus 30, and a body that stops at 18 s times out at 48 s. Below, connectTimeout, receiveTimeout and stallTimeout with their defaults."></picture>

An answer that stays quiet on purpose, such as a stream of events, would be cut off by the last limit. Pass `stallTimeout: false` to `requestStream` for those.

## Reading a field that the models leave out

If a call has a method but its model lacks a value that you know the server sends, you do not need a raw request. Turn on `keepRaw`, and every model keeps the JSON it was made from:

```dart
PlexClient.keepRaw = true;

final track = await plex.library.item(ratingKey: ratingKey);
print(track?.raw?['musicAnalysis']);
```

It is off by default because of memory: a page of tracks then takes more than twice as much. Set it once when the app starts, since it applies to all clients and only to what is read afterwards. While it is off, `raw` is `null`.

Events and `PlexTranscodeDecision` are exceptions, and always have their `raw`.

## Trusting a certificate of your own

A server with a certificate that you signed yourself is refused by default, and the exception answers true to `isCertificateError`. Tell the client which certificate to trust. The WebSocket of `notifications` does not go through `httpClient`, so it needs the same certificate in `webSocketConnector`:

```dart
import 'dart:io';
import 'package:http/io_client.dart';
import 'package:web_socket_channel/io.dart';

final context = SecurityContext(withTrustedRoots: true)
  ..setTrustedCertificatesBytes(certificate);

final plex = PlexClient(
  credentials: credentials,
  httpClient: IOClient(HttpClient(context: context)),
  webSocketConnector: (uri, connectTimeout) => IOWebSocketChannel.connect(
    uri,
    customClient: HttpClient(context: context),
    connectTimeout: connectTimeout,
  ),
);
```

`certificate` holds the bytes of a PEM file that comes with your app or that the user has chosen. The same two parameters serve for a client certificate or a proxy. The address passed to `webSocketConnector` contains the token, so do not log it. The event source is an ordinary request and already uses your `httpClient`.

## Testing your app

Your code can be tested without a server. `MockClient`, from `package:http`, answers in its place:

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('lists the libraries', () async {
    final plex = PlexClient(
      credentials: credentials,
      httpClient: MockClient((request) async {
        if (request.url.path != '/library/sections') {
          return http.Response('', 404);
        }
        return http.Response(
          jsonEncode({
            'MediaContainer': {
              'Directory': [
                {'key': '1', 'type': 'artist', 'title': 'Music'},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    plex.connect('http://server.test', accessToken: 'token');

    final sections = await plex.library.sections();
    expect(sections.single.title, 'Music');
  });
}
```

Write the JSON as the server does. To see what your app does when the server is off, throw `http.ClientException('offline')` in the function.

A `MockClient` accepts any header, even one that a real connection refuses, so try the headers you add yourself against a real server once. The WebSocket does not go through it.
