// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Random sequences of what an app and a server do: requests, writes,
/// streams, cancellations, changes of user and server, retries, redirects,
/// cut bodies, a closed client. After every step, whatever the sequence,
/// the rules at the bottom of [_World] hold.
///
/// Time is not real: a timer fires only when a sequence says so. The seeds
/// are fixed, so a failure comes back; it is printed with the shortest
/// sequence that still shows it.
@TestOn('vm')
library;

// Everything opened here is closed by the steps, or checked at the end.
// ignore_for_file: cancel_subscriptions, close_sinks

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dart_plex/dart_plex.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import '_helpers/capturing_client.dart';

// What the twin package does in its own way.

PlexClient _client(http.Client server, List<_Renewal> renewals) => PlexClient(
  credentials: testCredentials,
  httpClient: server,
  retryPolicy: const PlexRetryPolicy(),
  tokenRenewer: (old) {
    if (old == null) return Future.value();
    final next = Completer<String?>();
    renewals.add((next, old));
    return next.future;
  },
)..connect('http://a');

void _signIn(PlexClient client, String token) => client.setToken(token);

String? _tokenOf(http.BaseRequest request) => request.headers['X-Plex-Token'];

/// How often a request that must not be repeated may still go out: a second
/// time with a new token, after the server refused the old one.
const _mostSends = 2;

// The rest is the same in both packages.

void main() {
  test('no sequence breaks a rule', () async {
    for (var seed = 0; seed < 3000; seed++) {
      final steps = _sequence(seed);
      final deaf = seed % 3 == 0;
      final broken = await _World(deaf: deaf).run(steps);
      if (broken.isEmpty) continue;
      final (shortest, why) = await _shorten(steps, broken, deaf: deaf);
      fail('Seed $seed: $why\n${shortest.join('\n')}');
    }
  });
}

enum _Do {
  read(4),
  readAlone(1),
  bytes(1),
  write(2),
  stream(1),
  changeUser(1),
  changeServer(1),
  cancel(1),
  answer(6),
  body(2),
  timer(2),
  listener(1),
  expire(1),
  renewed(2),
  close(1);

  /// How often it comes up, against the others.
  final int weight;
  const _Do(this.weight);
}

/// One step; [a] and [b] choose among what is there when it runs.
final class _Step {
  final _Do what;
  final int a;
  final int b;
  const _Step(this.what, this.a, this.b);

  @override
  String toString() => '  ${what.name} $a $b';
}

List<_Step> _sequence(int seed) {
  final random = Random(seed);
  final choices = [
    for (final what in _Do.values)
      for (var i = 0; i < what.weight; i++) what,
  ];
  return [
    for (var i = 0; i < 5 + random.nextInt(40); i++)
      _Step(
        choices[random.nextInt(choices.length)],
        random.nextInt(1000),
        random.nextInt(1000),
      ),
  ];
}

/// Leaves steps out while the sequence still breaks a rule.
Future<(List<_Step>, String)> _shorten(
  List<_Step> steps,
  List<String> broken, {
  required bool deaf,
}) async {
  var shortest = steps;
  var why = broken.first;
  for (var i = 0; i < shortest.length;) {
    final without = [...shortest]..removeAt(i);
    final found = await _World(deaf: deaf).run(without);
    if (found.isEmpty) {
      i++;
    } else {
      shortest = without;
      why = found.first;
      i = 0;
    }
  }
  return (shortest, why);
}

/// Ends a refused token's wait for the next one.
typedef _Renewal = (Completer<String?>, String);

/// A call the app made, with what was true when it made it.
final class _Call {
  final int number;
  final _Do kind;
  final String? token;
  final String host;
  final String path;

  /// The version of [path] that the app has already written.
  final int written;
  final PlexCancelToken? cancel;
  bool done = false;
  bool cancelled = false;
  StreamSubscription<List<int>>? listener;

  _Call(
    this.number,
    this.kind,
    this.token,
    this.host,
    this.path,
    this.written,
    this.cancel,
  );

  String? get user => _userOf(token);
  bool get once => kind == _Do.write || kind == _Do.readAlone;

  @override
  String toString() => 'call $number (${kind.name} $host$path as $user)';
}

String? _userOf(String? token) => token?.split('-').first;

/// A request that reached the server.
final class _Request {
  final int number;
  final http.BaseRequest request;

  /// The version of the path when it arrived.
  final int version;
  final answer = Completer<http.StreamedResponse>();
  StreamController<List<int>>? body;
  List<int> rest = const [];

  _Request(this.number, this.request, this.version);

  String? get token => _tokenOf(request);
  String get host => request.url.host;
  String get path => request.url.path.replaceFirst('/moved', '');
}

final class _Timer implements Timer {
  final Duration due;
  final void Function() callback;
  final Set<_Timer> all;
  _Timer(this.due, this.callback, this.all) {
    all.add(this);
  }

  @override
  void cancel() => all.remove(this);
  @override
  bool get isActive => all.contains(this);
  @override
  int get tick => 0;
}

final class _World extends http.BaseClient {
  /// Whether the client of the app forgets to pass a cancellation on. What
  /// the server sends then goes on, but no call may wait for it.
  final bool deaf;
  _World({required this.deaf});

  final broken = <String>[];
  final timers = <_Timer>{};
  Duration now = Duration.zero;

  // The server.
  final waiting = <_Request>[];
  final bodies = <_Request>[];
  final versions = <String, int>{};
  final refused = <String>{};
  final sends = <String, int>{};
  int requests = 0;

  // The app.
  late final PlexClient client;
  final calls = <_Call>[];
  final cancels = <PlexCancelToken>[];
  final written = <String, int>{};
  final renewals = <_Renewal>[];
  String host = 'a';
  String? token;
  int tokens = 0;
  bool closed = false;

  late final Zone zone = Zone.root.fork(
    specification: ZoneSpecification(
      createTimer: (_, _, zone, wait, callback) =>
          _Timer(now + wait, () => zone.run(callback), timers),
      handleUncaughtError: (_, _, _, error, _) =>
          broken.add('an error nobody caught: $error'),
    ),
  );

  Future<List<String>> run(List<_Step> steps) async {
    zone.run(() {
      client = _client(this, renewals);
      signIn('ann');
    });
    for (final step in steps) {
      zone.run(() => take(step));
      await settle();
      check();
      if (broken.isNotEmpty) return broken;
    }
    zone.run(client.close);
    closed = true;
    // Everything gets its answer in the end, and every wait its time.
    for (var i = 0; i < 200 && !idle; i++) {
      zone.run(() {
        for (final call in calls) {
          call.listener?.resume();
        }
        for (final request in [...waiting]) {
          reply(request, 200, whole: true);
        }
        for (final request in [...bodies]) {
          finish(request);
        }
        for (final (next, _) in renewals) {
          next.complete(null);
        }
        renewals.clear();
        if (waiting.isEmpty && bodies.isEmpty) fireTimer();
      });
      await settle();
    }
    check();
    checkEnd();
    return broken;
  }

  bool get idle =>
      waiting.isEmpty &&
      bodies.isEmpty &&
      renewals.isEmpty &&
      timers.isEmpty &&
      calls.every((call) => call.done);

  /// Lets everything run that does not wait for a step.
  Future<void> settle() => Zone.root.run(() async {
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  });

  void take(_Step step) {
    final _Step(:what, :a, :b) = step;
    switch (what) {
      case _Do.read || _Do.readAlone || _Do.bytes || _Do.write || _Do.stream:
        if (!closed) ask(what, a, b);
      case _Do.changeUser:
        switch (a % 3) {
          case 0:
            token = null;
            client.clearSession();
          case final n:
            signIn(const ['ann', 'bob'][n - 1]);
        }
      case _Do.changeServer:
        host = const ['a', 'b'][a % 2];
        if (!closed) client.connect('http://$host');
      case _Do.cancel:
        if (cancels.isEmpty) return;
        final cancel = cancels[a % cancels.length]..cancel();
        for (final call in calls) {
          // A paused listener hears of it when it goes on.
          if (call.cancel == cancel && !(call.listener?.isPaused ?? false)) {
            call.cancelled = true;
          }
        }
      case _Do.answer:
        if (waiting.isEmpty) return;
        final request = waiting[a % waiting.length];
        switch (b % 12) {
          case 0 || 1:
            waiting.remove(request);
            request.answer.completeError(
              http.ClientException('Connection reset', request.request.url),
            );
          case 2:
            reply(request, 503, whole: true, retryAfter: b.isEven);
          case 3:
            reply(request, 404, whole: true);
          case 4:
            reply(request, 302, whole: true, to: 'http://$host');
          case 5:
            reply(request, 302, whole: true, to: 'http://elsewhere');
          case 6 || 7:
            reply(request, 200, whole: true);
          default:
            reply(request, 200, whole: false);
        }
      case _Do.body:
        if (bodies.isEmpty) return;
        final request = bodies[a % bodies.length];
        if (b % 3 == 0) {
          finish(request, error: 'Connection cut');
        } else if (b % 3 == 1 && request.rest.length > 5) {
          request.body!.add(request.rest.sublist(0, 5));
          request.rest = request.rest.sublist(5);
        } else {
          finish(request);
        }
      case _Do.timer:
        fireTimer();
      case _Do.listener:
        final open = [
          for (final call in calls)
            if (call.listener != null && !call.done) call,
        ];
        if (open.isEmpty) return;
        final call = open[a % open.length];
        switch (b % 3) {
          case 0:
            call.listener!.pause();
          case 1:
            call.listener!.resume();
          case 2:
            call.listener!.cancel().ignore();
            call.done = true;
        }
      case _Do.expire:
        if (token case final current?) refused.add(current);
      case _Do.renewed:
        if (renewals.isEmpty) return;
        final (next, old) = renewals.removeAt(a % renewals.length);
        switch (b % 4) {
          case 0:
            next.complete(null);
          case 1:
            next.completeError(StateError('the renewal failed'));
          default:
            final renewed = '${_userOf(old)}-${tokens++}';
            if (token == old) token = renewed;
            next.complete(renewed);
        }
      case _Do.close:
        if (b % 4 != 0) return;
        client.close();
        closed = true;
    }
  }

  void signIn(String user) => _signIn(client, token = '$user-${tokens++}');

  void fireTimer() {
    if (timers.isEmpty) return;
    final next = timers.reduce((a, b) => b.due < a.due ? b : a);
    timers.remove(next);
    if (next.due > now) now = next.due;
    next.callback();
  }

  // What the app asks for, and what it makes of the answer.

  void ask(_Do kind, int a, int b) {
    final cancel = switch (b % 3) {
      0 => null,
      1 => PlexCancelToken(),
      _ => cancels.isEmpty ? null : cancels[a % cancels.length],
    };
    if (cancel != null && !cancels.contains(cancel)) cancels.add(cancel);
    final path = a % 4 == 0 ? '/other' : '/page';
    final call = _Call(
      calls.length,
      kind,
      token,
      host,
      path,
      written['$host$path'] ?? 0,
      cancel,
    );
    calls.add(call);
    // The token goes with the call, or with a view of the client.
    final view = cancel != null && a % 5 == 0;
    final from = view ? client.withCancelToken(cancel) : client;
    final own = view ? null : cancel;
    final headers = call.once ? {'X-Call': '${call.number}'} : null;
    final Future<Object?> answer = switch (kind) {
      _Do.bytes =>
        from
            .requestBytes(path, absoluteUrl: false, cancelToken: own)
            .then((res) => jsonDecode(utf8.decode(res.data!))),
      _Do.stream =>
        from
            .requestStream('http://$host$path', cancelToken: own)
            .then((res) => listenTo(call, res.stream, paused: a % 7 == 0)),
      _ =>
        from
            .request<Map<String, Object?>>(
              path,
              method: kind == _Do.write ? 'POST' : 'GET',
              data: kind == _Do.write ? const {'a': 1} : null,
              extraHeaders: headers,
              coalesce: kind != _Do.readAlone,
              cancelToken: own,
            )
            .then((res) => res.data),
    };
    unawaited(
      answer.then(
        (value) => answered(call, value),
        onError: (Object e) => failed(call, e),
      ),
    );
  }

  Future<Object?> listenTo(
    _Call call,
    Stream<List<int>> body, {
    required bool paused,
  }) {
    final all = <int>[];
    final done = Completer<Object?>();
    call.listener = body.listen(
      all.addAll,
      onError: (Object e) {
        if (!done.isCompleted) done.completeError(e);
      },
      onDone: () {
        if (!done.isCompleted) done.complete(jsonDecode(utf8.decode(all)));
      },
    );
    if (paused) call.listener!.pause();
    return done.future;
  }

  void answered(_Call call, Object? value) {
    call.done = true;
    if ((call.cancel?.isCancelled ?? false) && call.kind != _Do.write) {
      broken.add('$call has an answer after it was cancelled');
      return;
    }
    if (value is! Map) {
      broken.add('$call has a strange answer: $value');
      return;
    }
    if (value['user'] != call.user) {
      broken.add('$call has the answer of ${value['user']}');
    }
    if (value['host'] != call.host || value['path'] != call.path) {
      broken.add('$call has the answer of ${value['host']}${value['path']}');
    }
    if (call.kind == _Do.write) {
      written['${call.host}${call.path}'] =
          versions['${call.host}${call.path}'] ?? 0;
    } else if ((value['version'] as int) < call.written) {
      broken.add('$call has an answer older than what was written before it');
    }
    // Another caller of the same answer must not see this.
    final list = value['list'] as List;
    if (list.length != 1) broken.add('$call has a list another call changed');
    list.add(2);
  }

  void failed(_Call call, Object error) {
    call.done = true;
    if (error is! PlexException) {
      broken.add('$call ends with a ${error.runtimeType}: $error');
      return;
    }
    final cancelled = call.cancel?.isCancelled ?? false;
    if (error.type == PlexErrorType.cancelled && !cancelled) {
      broken.add('$call says cancelled, and was not');
    }
    if (error.type == PlexErrorType.auth &&
        call.token != null &&
        refused.isEmpty &&
        // Not by another server that this one sent the call to.
        (error.body?.contains('"host":"${call.host}"') ?? true)) {
      broken.add('$call is told to sign in, and its token is good: $error');
    }
  }

  // The server.

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final path = request.url.path.replaceFirst('/moved', '');
    final arrived = _Request(
      requests++,
      request,
      versions['${request.url.host}$path'] ?? 0,
    );
    waiting.add(arrived);
    checkRequest(arrived);
    if (deaf) return arrived.answer.future;
    unawaited(
      (request as http.Abortable).abortTrigger!.then((_) {
        final error = http.RequestAbortedException(request.url);
        if (waiting.remove(arrived)) {
          arrived.answer.completeError(error);
        } else if (bodies.remove(arrived)) {
          arrived.body!.addError(error);
          arrived.body!.close().ignore();
        }
      }),
    );
    return arrived.answer.future;
  }

  void reply(
    _Request request,
    int status, {
    required bool whole,
    bool retryAfter = false,
    String? to,
  }) {
    waiting.remove(request);
    final token = request.token;
    final user = refused.contains(token) ? null : _userOf(token);
    final key = '${request.host}${request.path}';
    final code = user == null ? 401 : status;
    if (request.request.method == 'POST' && code == 200) {
      versions.update(key, (n) => n + 1, ifAbsent: () => 1);
    }
    final body = request.body = StreamController(
      onCancel: () => bodies.remove(request),
    );
    request.rest = utf8.encode(
      jsonEncode({
        'user': user,
        'host': request.host,
        'path': request.path,
        'version': request.version,
        'list': [1],
      }),
    );
    // Half the answers come through a client that looks at the body.
    Stream<List<int>> watched() async* {
      // Not `yield*`: such a client holds a cancellation back until the
      // next chunk, or the error, reaches it.
      await for (final chunk in body.stream) {
        yield chunk;
      }
    }

    request.answer.complete(
      http.StreamedResponse(
        request.number.isOdd ? watched() : body.stream,
        code,
        headers: {
          'content-type': 'application/json',
          if (retryAfter) 'retry-after': '1',
          if (to != null) 'location': '$to/moved${request.path}',
        },
      ),
    );
    bodies.add(request);
    if (whole) finish(request);
  }

  void finish(_Request request, {String? error}) {
    bodies.remove(request);
    final body = request.body!;
    if (error == null) {
      body.add(request.rest);
    } else {
      body.addError(http.ClientException(error, request.request.url));
    }
    body.close().ignore();
  }

  // The rules.

  void checkRequest(_Request sent) {
    if (sent.host == 'elsewhere') {
      if (sent.token != null) broken.add('a token went to another host');
      return;
    }
    if (sent.request.url.path.startsWith('/moved')) return;
    if (sent.request.headers['X-Call'] case final call?) {
      final times = sends.update(call, (n) => n + 1, ifAbsent: () => 1);
      if (times > _mostSends) broken.add('call $call went out $times times');
    }
    final asked = calls.any(
      (call) =>
          !call.done &&
          call.host == sent.host &&
          call.path == sent.path &&
          call.user == _userOf(sent.token) &&
          (call.kind == _Do.write) == (sent.request.method == 'POST'),
    );
    if (!asked) {
      broken.add(
        '${sent.request.method} ${sent.request.url} as '
        '${_userOf(sent.token)}: nobody asks for that any more',
      );
    }
  }

  void check() {
    for (final call in calls) {
      if (!call.done && call.cancelled) {
        broken.add('$call was cancelled, and still waits');
      }
    }
    if (calls.any((call) => !call.done)) return;
    if (timers.isNotEmpty) broken.add('a timer is left with nothing to do');
    if (deaf) return;
    if (waiting.isNotEmpty) broken.add('a request is left with nobody waiting');
    if (bodies.isNotEmpty) broken.add('a body is left with nobody reading');
  }

  void checkEnd() {
    for (final call in calls) {
      if (!call.done) broken.add('$call never ends');
    }
    if (cancels.any((cancel) => cancel.listenerCount > 0)) {
      broken.add('a cancel token still holds a request');
    }
  }
}
