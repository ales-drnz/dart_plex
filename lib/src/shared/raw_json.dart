// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

/// The switch behind each model's `raw` map. Not exported.
library;

/// Whether the models built on this isolate keep the JSON they were read
/// from in their `raw` field. Off by default: a page of models then holds
/// only its typed fields, not the decoded body behind them too.
///
/// The typed calls read it when their request starts and parse the
/// answer with that value, on the caller's isolate or a background one;
/// a few read it as they parse. Change it between requests.
bool keepRawJson = false;

/// [json] when [keepRawJson] is on; `null` otherwise.
Map<String, Object?>? kept(Map<String, Object?> json) =>
    keepRawJson ? json : null;

/// Runs [parse] with [keepRawJson] set to [keep], then puts it back.
T parseKeeping<T>(bool keep, T Function() parse) {
  final before = keepRawJson;
  keepRawJson = keep;
  try {
    return parse();
  } finally {
    keepRawJson = before;
  }
}
