// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Calls every public method of every sub-API through `dart:mirrors`, and
/// matches what it sends to the routes of the pinned OpenAPI documents.
/// Shared by `spec_contract_test.dart` (nothing the documents do not have is
/// sent) and `spec_coverage_test.dart` (everything they have can be sent).
///
/// Two documents are pinned in `docs/`. `plex-official-openapi.json` is
/// Plex's own, published at <https://developer.plex.tv/pms/>, and is the
/// reference. `plex-api-spec.yaml` is the community's, and adds the routes
/// the first one leaves out.
library;

import 'dart:convert';
import 'dart:io';
// Dart 3.14 deprecates dart:mirrors. These tests walk every sub-API method
// by reflection and run on the VM only; nothing in lib/ uses mirrors.
// ignore: deprecated_member_use
import 'dart:mirrors';
import 'dart:typed_data';

import 'package:dart_plex/dart_plex.dart';
import 'package:yaml/yaml.dart';

import 'capturing_client.dart';
import 'spec_gaps.dart';

/// One filter of each kind, so every field name is checked.
final _filters = <PlexFilter>[
  PlexFilter.genre(1),
  PlexFilter.yearAfter(2019),
  PlexFilter.titleIs('x'),
  PlexFilter.rated(),
  PlexFilter.unplayed(),
];

/// Routes PMS serves that neither document lists, with the methods and query parameters verified on a real server.
const _extraRoutes = <String, Map<String, List<String>>>{
  // 200 with the genre index; verified on PMS 1.43.2.
  '/library/sections/{sectionId}/genre': {
    'GET': ['type'],
  },
  // The document's "firstCharacters" answers 404; this is the real one.
  '/library/sections/{sectionId}/firstCharacter/{letter}': {
    // As /all, for the titles under one letter; verified on PMS 1.43.2.
    'GET': [
      'type', 'sort', 'X-Plex-Container-Start', 'X-Plex-Container-Size', //
    ],
  },
  // The server passes these to the player as they are; verified on PMS 1.43.2
  // with a player of our own. The names are the ones players document.
  '/player/playback/seekTo': {
    'POST': [
      'X-Plex-Target-Client-Identifier', 'offset', 'type', 'commandID', //
    ],
  },
  '/player/playback/skipNext': {
    'POST': ['X-Plex-Target-Client-Identifier', 'type', 'commandID'],
  },
  '/player/playback/skipPrevious': {
    'POST': ['X-Plex-Target-Client-Identifier', 'type', 'commandID'],
  },
  '/library/sections/{sectionId}/firstCharacter': {
    'GET': ['type', 'sort'],
  },
  // Legacy flat search, 200; verified on PMS 1.43.2.
  '/search': {
    'GET': ['query', 'limit'],
  },
  // Stop and ping of a live music session answered 200; verified on PMS 1.43.2.
  '/video/:/transcode/universal/ping': {
    'GET': ['session'],
  },
  '/video/:/transcode/universal/stop': {
    'GET': ['session'],
  },
  // GET /:/timeline is what counted plays in the timeline probes; verified on PMS 1.43.2
  // (the document lists only POST).
  '/:/timeline': {
    'GET': [
      'ratingKey', 'key', 'state', 'time', 'duration', 'continuing', //
      'playQueueItemID', 'updated', 'offline', 'timeToFirstFrame', //
      'timeStalled', 'bandwidth', 'bufferedTime', 'bufferedSize',
    ],
  },
  // Creating a section is a POST (the bootstrap does it); the document
  // lists only GET /library/sections.
  '/library/sections': {
    'POST': [
      'name', 'type', 'agent', 'scanner', 'language', 'location', //
      'importFromiTunes', 'metadataAgentProviderGroupId', 'relative',
      // Agent preferences as prefs[name]=value, as 0.1 sent them; the
      // bootstrap's own section creation sends none (NOT verified).
      'prefs',
    ],
  },
  // NOT verified (needs Plex Pass): the document says POST; the wrapper
  // sends GET, as python-plexapi does.
  '/status/sessions/terminate': {
    'GET': ['sessionId', 'reason'],
  },
  // POST answers 200 with an empty container, GET and PUT 404, on PMS
  // 1.43.2 without tuners: the document's GET is the wrong one.
  '/media/grabbers/devices/discover': {'POST': []},
  // The document lists only PUT (updateCollectionItem). Verified on PMS
  // 1.43.2: PUT answers 404 and leaves the item, DELETE answers 200 and
  // removes it. This allows DELETE on this one route and nothing else.
  '/library/collections/{collectionId}/items/{itemId}': {'DELETE': []},
  // Deletes the collection; 404 for a key that is not a collection's.
  // Verified on PMS 1.43.6. The document's
  // /library/sections/{sectionId}/collection/{collectionId} only empties it.
  '/library/collections/{collectionId}': {'DELETE': []},
};

/// Methods not called, with why.
const skippedMethods = <String, String>{
  // plex.tv, not PMS: outside the document.
  'PlexAccountApi.*': 'plex.tv account API, not part of the PMS document',
  // These follow a key the server handed out, so the path is the server's.
  'PlexHubsApi.drill': 'follows Hub.key',
  'PlexPlayersApi.send': 'the route is the command of a player',
  'PlexStreamingApi.lyrics': 'follows a lyrics stream key',
  'PlexSessionsApi.deleteHistoryEntry': 'follows PlexHistoryEntry.historyKey',
  'PlexLibraryApi.filterValues': 'follows PlexLibraryFilter.valuesKey',
  'PlexLiveTvApi.dvrChannels': 'follows a DVR key',
  'PlexNotificationsApi.connectWebSocket': 'WebSocket',
  'PlexNotificationsApi.closeWebSocket': 'WebSocket',
  'PlexNotificationsApi.connectEventSource': 'long-lived stream',
  'PlexNotificationsApi.closeEventSource': 'long-lived stream',
};

final class SpecRoute {
  final String path;
  final RegExp pattern;
  final int literals;
  final Map<String, Set<String>> paramsByMethod;

  SpecRoute(this.path, this.pattern, this.literals, this.paramsByMethod);
}

final Map<String, Object?> _official =
    jsonDecode(File('docs/plex-official-openapi.json').readAsStringSync())
        as Map<String, Object?>;

final YamlMap _community =
    loadYaml(File('docs/plex-api-spec.yaml').readAsStringSync()) as YamlMap;

const _methods = {'get', 'post', 'put', 'delete', 'patch'};

/// The operations of [spec], by route and method, with the query parameters
/// each one declares.
Map<String, Map<String, Set<String>>> _operationsOf(
  Map<Object?, Object?> spec,
) {
  /// A parameter, following one `\$ref` into `components`.
  Map<Object?, Object?> parameter(Object? p) {
    if (p is! Map) return const {};
    final ref = p[r'$ref'];
    if (ref is! String) return p;
    Object? o = spec;
    for (final part in ref.split('/').skip(1)) {
      o = (o as Map?)?[part];
    }
    return o is Map ? o : const {};
  }

  final out = <String, Map<String, Set<String>>>{};
  (spec['paths']! as Map).forEach((path, ops) {
    // An example path left in the document (/playQueues/1) would outrank
    // the real template; numeric literal segments are not routes.
    if ((path as String).split('/').any((s) => int.tryParse(s) != null)) {
      return;
    }
    final shared = (ops as Map)['parameters'] as List?;
    ops.forEach((method, op) {
      if (op is! Map || !_methods.contains(method)) return;
      (out[_clean(path)] ??= {})[(method as String).toUpperCase()] = {
        for (final p in [...?(op['parameters'] as List?), ...?shared])
          if (parameter(p) case {'in': 'query', 'name': final String n}) n,
      };
    });
  });
  return out;
}

/// The documents spell a few routes with a trailing slash, and the official
/// one spells `start.*` for every extension.
String _clean(String path) {
  final p = path.replaceAll('start.*', 'start.{extension}');
  return p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;
}

/// A route without the names of its placeholders: the two documents name
/// them differently.
String _shape(String path) =>
    _clean(path).replaceAll(RegExp(r'\{[^}]*\}'), '{}').toLowerCase();

/// The operations of both documents, by route: the community's only where
/// the official one has none. A route both have is spelt as the official one
/// does, and declares the parameters of both.
({
  Map<String, Map<String, Set<String>>> official,
  Map<String, Map<String, Set<String>>> community,
})
_documents() {
  final official = _operationsOf(_official);
  final byShape = {for (final p in official.keys) _shape(p): p};
  final community = <String, Map<String, Set<String>>>{};
  _operationsOf(_community).forEach((path, ops) {
    (community[byShape[_shape(path)] ?? path] ??= {}).addAll(ops);
  });
  return (official: official, community: community);
}

/// The routes of both documents, and [_extraRoutes].
List<SpecRoute> loadSpecRoutes() {
  final (:official, :community) = _documents();
  final merged = <String, Map<String, Set<String>>>{};
  for (final source in [
    official,
    community,
    {
      for (final e in _extraRoutes.entries)
        e.key: {for (final m in e.value.entries) m.key: m.value.toSet()},
    },
  ]) {
    source.forEach((path, ops) {
      ops.forEach((method, parameters) {
        ((merged[path] ??= {})[method] ??= {}).addAll(parameters);
      });
    });
  }
  return [for (final e in merged.entries) _route(e.key, e.value)];
}

SpecRoute _route(String path, Map<String, Set<String>> byMethod) {
  // A placeholder can be a whole segment ({itemId}) or part of one
  // ({streamId}.{ext}).
  final pattern = RegExp(
    '^${path.toLowerCase().split('/').map((s) => s.replaceAllMapped(RegExp(r'\{[^}]+\}'), (_) => '\u0000')).map((s) => s.split('\u0000').map(RegExp.escape).join('[^/]+')).join('/')}\$',
  );
  return SpecRoute(
    path,
    pattern,
    path.split('/').where((s) => !s.contains('{')).length,
    byMethod,
  );
}

/// The most specific route matching [path], preferring one that documents
/// [method] (two templates can
/// share a shape and differ by method).
SpecRoute? matchRoute(List<SpecRoute> routes, String path, String method) {
  final lower = path.toLowerCase();
  SpecRoute? best;
  int score(SpecRoute r) =>
      r.literals * 2 + (r.paramsByMethod.containsKey(method) ? 1 : 0);
  for (final r in routes) {
    if (!r.pattern.hasMatch(lower)) continue;
    if (best == null || score(r) > score(best)) best = r;
  }
  return best;
}

/// The key of the one entry every stand-in map carries. A map is spread into
/// the query (`args`, `changes`: its keys are the caller's) or nested under
/// its own name (`prefs[key]=…`).
const freeFormKey = 'freeFormKey';

/// The name a query key is checked under: `prefs[x]` is `prefs`.
String outerName(String key) {
  final i = key.indexOf('[');
  return i > 0 && key.endsWith(']') ? key.substring(0, i) : key;
}

/// Left out of a call.
const _omit = #omit;

/// Arguments that must not be the generic stand-in, per method.
const _overrides = <String, Map<Symbol, Object?>>{
  'PlexStreamingApi.startAudioTranscode': {
    #protocol: PlexStreamingProtocol.hls,
  },
  'PlexStreamingApi.directFileUrl': {#partKey: '/library/parts/1/2/file.flac'},
};

/// A stand-in value for a parameter of [type], or `#skip` when there is
/// none (the parameter is then left out if it may be).
Object? _value(TypeMirror type, String name, [Object? defaultValue]) {
  if (name == 'extraHeaders') return #skip;
  if (type is! ClassMirror) return #skip;
  final t = type.reflectedType;
  if (t == String) {
    return name.toLowerCase().contains('date') ? '2026-01-01' : 'x';
  }
  if (t == int || t == num) return 1;
  if (t == Object) return 'x';
  if (t == double) return 1.5;
  // A flag may be sent only where it differs from its default.
  if (t == bool) return defaultValue != true;
  if (t == Duration) return const Duration(seconds: 1);
  if (t == DateTime) return DateTime.utc(2026);
  if (t == Uint8List) return Uint8List.fromList([1]);
  if (t == PlexCancelToken) return #skip;
  if (type.isEnum) {
    return (type.getField(#values).reflectee as List<Object?>).first;
  }
  if (t == PlexFilter) return PlexFilter.genre(1);
  if (t == PlexLibraryFilter) {
    return PlexLibraryFilter.fromJson(const {
      'filter': 'genre',
      'title': 'Genre',
      'filterType': 'string',
      'key': '/library/sections/1/genre',
    });
  }
  if (t == List<PlexFilter>) return _filters;
  if (type.simpleName == #List) {
    final arg = type.typeArguments.single;
    final inner = _value(arg, name);
    return inner == #skip ? #skip : _list(arg, inner);
  }
  if (type.simpleName == #Map) {
    final v = (type.typeArguments.last as ClassMirror).reflectedType;
    if (v == String) return <String, String>{freeFormKey: 'x'};
    if (v == Object) return <String, Object>{freeFormKey: 'x'};
    return <String, Object?>{freeFormKey: 'x'};
  }
  return _filled(type);
}

/// An object of [type] with every argument of its constructor filled, so
/// all the options it can hold are sent.
Object? _filled(ClassMirror type) {
  final constructor = type.declarations.values
      .whereType<MethodMirror>()
      .where((m) => m.isConstructor && m.constructorName == Symbol.empty)
      .firstOrNull;
  if (constructor == null || type.isAbstract) return #skip;
  final positional = <Object?>[];
  final named = <Symbol, Object?>{};
  for (final p in constructor.parameters) {
    final v = _argument(p);
    if (v == #skip) {
      if (!p.isOptional) return #skip;
      continue;
    }
    if (p.isNamed) {
      named[p.simpleName] = v;
    } else {
      positional.add(v);
    }
  }
  return type.newInstance(Symbol.empty, positional, named).reflectee;
}

/// A typed one-element list, so `List<String>` parameters accept it.
Object _list(TypeMirror arg, Object? element) =>
    ((reflectType(List, [(arg as ClassMirror).reflectedType]) as ClassMirror)
            .newInstance(#filled, [1, element], {#growable: true})
            .reflectee)
        as Object;

bool _deprecated(DeclarationMirror d) =>
    d.metadata.any((m) => m.reflectee is Deprecated);

/// One request a sub-API sent, or one URL it built.
final class SpecCall {
  /// `PlexLibraryApi.allByType`.
  final String name;

  /// HTTP method.
  final String method;

  /// Where it went.
  final Uri uri;

  /// The JSON body, or `null` without one.
  final Object? json;

  /// Whether it had a body, JSON or not.
  final bool hasBody;

  SpecCall(this.name, this.method, this.uri, this.json, {this.hasBody = false});
}

/// What [callEverySubApi] found.
final class SpecCalls {
  /// Every request, of every method.
  final List<SpecCall> sent = [];

  /// The methods that sent nothing, with why.
  final List<String> uncalled = [];

  /// The entries of [skippedMethods] that name a method.
  final Set<String> skippedSeen = {};
}

/// The value to pass for [p].
Object? _argument(ParameterMirror p) => _value(
  p.type,
  MirrorSystem.getName(p.simpleName),
  p.hasDefaultValue ? p.defaultValue?.reflectee : null,
);

/// Calls each method with every optional argument filled, then once
/// without each of them: some arguments choose the route, or replace each
/// other. A flag is passed the opposite of its default, so all of it is done
/// again with the flags left out.
Future<SpecCalls> callEverySubApi() async {
  final out = SpecCalls();
  final adapter = CapturingAdapter()
    // The two start methods build their URL from a decision.
    ..respond = (r) => r.uri.path.endsWith('/decision')
        ? CannedResponse.json(const {
            'MediaContainer': {'generalDecisionCode': 1001},
          })
        : null;
  // A client for each call: playlist writes delay the ones after them.
  InstanceMirror fresh(Symbol api) =>
      reflect(testClient(adapter, jsonIsolateThreshold: 1 << 30)).getField(api);
  final apis = reflectClass(PlexClient).declarations.values
      .whereType<VariableMirror>()
      .where((v) => !v.isPrivate && !v.isStatic)
      .map((v) => v.simpleName)
      .where(
        (n) => MirrorSystem.getName(fresh(n).type.simpleName).endsWith('Api'),
      );
  for (final field in apis) {
    final api = fresh(field).type;
    final apiName = MirrorSystem.getName(api.simpleName);
    final methods = api.instanceMembers.values.where(
      (m) =>
          m.isRegularMethod &&
          !m.isPrivate &&
          !m.isOperator &&
          !_deprecated(m) &&
          (m.owner as ClassMirror?)?.reflectedType != Object,
    );
    for (final m in methods) {
      final name = '$apiName.${MirrorSystem.getName(m.simpleName)}';
      final skipped = [name, '$apiName.*'].where(skippedMethods.containsKey);
      if (skipped.isNotEmpty) {
        out.skippedSeen.addAll(skipped);
        continue;
      }
      final positional = <Object?>[];
      final named = <Symbol, Object?>{};
      final optional = <Symbol>[];
      final flags = <Symbol>{};
      var callable = true;
      for (final p in m.parameters) {
        if (_deprecated(p)) continue;
        final v = _overrides[name]?[p.simpleName] ?? _argument(p);
        if (v == _omit) continue;
        if (v == #skip) {
          if (!p.isOptional) callable = false;
          continue;
        }
        if (p.isNamed) {
          named[p.simpleName] = v;
          if (p.isOptional) {
            optional.add(p.simpleName);
            if (v is bool) flags.add(p.simpleName);
          }
        } else {
          positional.add(v);
        }
      }
      if (!callable) {
        out.uncalled.add(name);
        continue;
      }
      final seen = out.sent.length;
      Object? failure;
      for (final without in [
        const <Symbol>{},
        for (final o in optional) {o},
        // With the flags at their defaults.
        if (flags.isNotEmpty) ...[
          flags,
          for (final o in optional) {o, ...flags},
        ],
      ]) {
        final before = adapter.requests.length;
        Object? result;
        try {
          result = fresh(field).invoke(
            m.simpleName,
            positional,
            {...named}..removeWhere((k, _) => without.contains(k)),
          );
          result = (result as InstanceMirror).reflectee;
          if (result is Future) result = await result;
          if (result is Stream) await result.first;
        } catch (e) {
          // The canned answer fits few endpoints; only the request matters.
          failure = e;
        }
        final url = switch (result) {
          final String s => s,
          (final String s, _) => s,
          PlexAudioTranscode(:final url) => url,
          PlexVideoTranscode(:final url) => url,
          PlexSubtitleTranscode(:final url) => url,
          _ => '',
        };
        out.sent.addAll([
          for (final r in adapter.requests.skip(before))
            SpecCall(
              name,
              r.method,
              r.uri,
              _json(r.body),
              hasBody: r.body.isNotEmpty,
            ),
          if (url.startsWith('http'))
            SpecCall(name, 'GET', Uri.parse(url), null),
        ]);
      }
      if (out.sent.length == seen) {
        out.uncalled.add('$name (sent nothing: $failure)');
      }
    }
  }
  return out;
}

Object? _json(Uint8List body) {
  try {
    return jsonDecode(utf8.decode(body));
  } on FormatException {
    return null;
  }
}

/// Every operation of the documents, by `METHOD /route`: all of the official
/// one, and what only the community's has.
Map<String, SpecOperation> loadSpecOperations({required bool official}) {
  final documents = _documents();
  return {
    for (final MapEntry(key: path, value: ops)
        in (official ? documents.official : documents.community).entries)
      for (final MapEntry(key: method, value: parameters) in ops.entries)
        if (official || documents.official[path]?[method] == null)
          '$method $path': SpecOperation(
            parameters: parameters,
            takesBody: _takesBody(
              official ? _official : _community,
              method,
              path,
            ),
          )
        // A route both have: only the parameters the official one lacks.
        else if (parameters.difference(documents.official[path]![method]!)
            case final more when more.isNotEmpty)
          '$method $path': SpecOperation(parameters: more),
  };
}

/// Whether [spec] gives a body to [method] of [path]. None of these bodies
/// has JSON fields of its own to compare.
bool _takesBody(Map<Object?, Object?> spec, String method, String path) =>
    (spec['paths']! as Map).entries.any(
      (e) =>
          _clean(e.key as String) == path &&
          ((e.value as Map)[method.toLowerCase()] as Map?)?['requestBody'] !=
              null,
    );

/// [calls] by the operation each one reached.
Map<String, SentToOperation> sentTo(SpecCalls calls) {
  final routes = loadSpecRoutes();
  final out = <String, SentToOperation>{};
  for (final call in calls.sent) {
    final route = matchRoute(routes, call.uri.path, call.method);
    if (route == null) continue;
    final at = out['${call.method} ${route.path}'] ??= SentToOperation();
    final keys = call.uri.queryParametersAll.keys;
    at.parameters.addAll(keys.map((k) => outerName(k).toLowerCase()));
    // The documents describe some objects under one name, whose fields PMS
    // reads as parameters of their own.
    if (keys.contains(freeFormKey)) {
      at.parameters.addAll(const ['prefs', 'args', 'field.query']);
    }
    if (keys.contains('year>>')) at.parameters.add('mediaquery');
    if (keys.contains('cols')) at.parameters.add('composite');
    if (call.json != null) at.bodies.add(call.json);
    at.sentBody |= call.hasBody;
  }
  return out;
}
