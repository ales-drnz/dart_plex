// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// Waits read from the timers that ask for them, not from a clock: a busy
/// machine changes nothing, and a test need not sit through the wait.
library;

import 'dart:async';

/// Runs [body] and adds to [asked] the duration of every timer it sets, and
/// to [set] the timer. One that [skip] accepts fires at once.
Future<T> notingTimers<T>(
  Future<T> Function() body, {
  List<Duration>? asked,
  List<Timer>? set,
  bool Function(Duration wait)? skip,
}) => runZoned(
  body,
  zoneSpecification: ZoneSpecification(
    createTimer: (self, parent, zone, wait, callback) {
      asked?.add(wait);
      final now = skip?.call(wait) ?? false;
      final timer = parent.createTimer(
        zone,
        now ? Duration.zero : wait,
        callback,
      );
      set?.add(timer);
      return timer;
    },
  ),
);
