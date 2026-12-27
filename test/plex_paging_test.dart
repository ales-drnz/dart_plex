// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

import 'package:dart_plex/dart_plex.dart';
import 'package:test/test.dart';

void main() {
  /// A fake endpoint over [rows] that records each page it was asked for.
  (Future<List<int>> Function(int, int), List<(int, int)>) source(int rows) {
    final asked = <(int, int)>[];
    Future<List<int>> fetch(int start, int size) async {
      asked.add((start, size));
      final end = start + size > rows ? rows : start + size;
      return start >= rows ? <int>[] : [for (var i = start; i < end; i++) i];
    }

    return (fetch, asked);
  }

  test('reads until a short page', () async {
    final (fetch, asked) = source(250);
    final pages = await PlexPaging.pages(fetch).toList();
    expect(pages.map((p) => p.length), [100, 100, 50]);
    expect(asked, [(0, 100), (100, 100), (200, 100)]);
  });

  test('an exact multiple costs one empty read to learn the end', () async {
    final (fetch, asked) = source(200);
    final rows = await PlexPaging.items(fetch).toList();
    expect(rows, hasLength(200));
    expect(asked, hasLength(3));
  });

  test('limit caps rows and the last request asks for what is left', () async {
    final (fetch, asked) = source(1000);
    final rows = await PlexPaging.items(fetch, limit: 130, start: 10).toList();
    expect(rows.first, 10);
    expect(rows, hasLength(130));
    expect(asked, [(10, 100), (110, 30)]);
  });

  test('cancelling the subscription stops further requests', () async {
    final (fetch, asked) = source(1000);
    await PlexPaging.pages(fetch, pageSize: 10).take(2).toList();
    expect(asked, hasLength(2));
  });

  test('pageSize must be positive', () {
    final (fetch, _) = source(1);
    expect(
      () => PlexPaging.pages(fetch, pageSize: 0).toList(),
      throwsArgumentError,
    );
  });

  test(
    'after a page longer than asked the next one starts at its end',
    () async {
      final asked = <int>[];
      final rows = await PlexPaging.items((start, size) async {
        asked.add(start);
        return [for (var i = start; i < start + size + 5 && i < 38; i++) i];
      }, pageSize: 10).toList();
      expect(rows, [for (var i = 0; i < 38; i++) i]);
      expect(asked, [0, 15, 30]);
    },
  );

  group('prefetch', () {
    test('asks for the same pages, and no more', () async {
      final (fetch, asked) = source(250);
      final pages = await PlexPaging.pages(fetch, prefetch: true).toList();
      expect(pages.map((p) => p.length), [100, 100, 50]);
      expect(asked, [(0, 100), (100, 100), (200, 100)]);
    });

    test('the next request is out before the listener has the page', () async {
      final (fetch, asked) = source(1000);
      final seen = <int>[];
      await for (final _ in PlexPaging.pages(
        fetch,
        pageSize: 10,
        limit: 30,
        prefetch: true,
      )) {
        seen.add(asked.length);
      }
      expect(seen, [2, 3, 3]);
      expect(asked, [(0, 10), (10, 10), (20, 10)]);
    });

    test('a failed page fails the stream when it is reached', () async {
      Future<List<int>> fetch(int start, int size) async {
        if (start >= 20) throw StateError('page $start');
        return [for (var i = start; i < start + size; i++) i];
      }

      final got = <int>[];
      await expectLater(
        PlexPaging.items(fetch, pageSize: 10, prefetch: true).forEach(got.add),
        throwsStateError,
      );
      expect(got, hasLength(20));
    });

    test(
      'a failed page nobody waits for any more is not an uncaught error',
      () async {
        Future<List<int>> fetch(int start, int size) async {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          if (start > 0) throw StateError('page $start');
          return [for (var i = start; i < start + size; i++) i];
        }

        final first = await PlexPaging.pages(
          fetch,
          pageSize: 10,
          prefetch: true,
        ).first;
        expect(first, hasLength(10));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      },
    );
  });

  group('atOnce', () {
    /// Pages of [total] numbers that arrive last first, and how many were
    /// on their way together at most.
    (Future<List<int>> Function(int, int), List<(int, int)>, int Function())
    slow(int total) {
      final asked = <(int, int)>[];
      var now = 0;
      var most = 0;
      return (
        (start, size) async {
          asked.add((start, size));
          if (++now > most) most = now;
          await Future<void>.delayed(
            Duration(milliseconds: asked.length.isOdd ? 6 : 1),
          );
          now--;
          return [for (var i = start; i < start + size && i < total; i++) i];
        },
        asked,
        () => most,
      );
    }

    test('three pages travel together and come in order', () async {
      final (fetch, asked, most) = slow(45);
      final rows = await PlexPaging.items(
        fetch,
        pageSize: 10,
        start: 5,
        atOnce: 3,
      ).toList();
      expect(rows, [for (var i = 5; i < 45; i++) i]);
      expect(most(), 3);
      expect(asked.length, lessThanOrEqualTo(4 + 3));
    });

    test('a limit asks for no row past it', () async {
      final (fetch, asked, _) = slow(1000);
      final rows = await PlexPaging.items(
        fetch,
        pageSize: 10,
        limit: 25,
        atOnce: 3,
      ).toList();
      expect(rows, hasLength(25));
      expect(asked, [(0, 10), (10, 10), (20, 5)]);
    });

    test('an error past the end reaches nobody, one before it does', () async {
      Future<List<int>> fetch(int start, int size) async {
        if (start >= 20) throw StateError('page $start');
        return [for (var i = start; i < 15 && i < start + size; i++) i];
      }

      final rows = PlexPaging.items(fetch, pageSize: 10, atOnce: 3);
      expect(await rows.toList(), hasLength(15));
      await expectLater(
        PlexPaging.items(fetch, pageSize: 5, atOnce: 3).toList(),
        completion(hasLength(15)),
      );
      await expectLater(
        PlexPaging.items(
          (start, size) async =>
              start == 10 ? throw StateError('page') : List.filled(size, 0),
          pageSize: 10,
          atOnce: 2,
        ).toList(),
        throwsStateError,
      );
    });

    test('only 1, 2 or 3', () {
      for (final atOnce in [0, 4]) {
        expect(
          PlexPaging.pages((_, _) async => <int>[], atOnce: atOnce).toList(),
          throwsArgumentError,
        );
      }
    });
  });
}
