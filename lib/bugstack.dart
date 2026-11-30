// SPDX-License-Identifier: Apache-2.0
/// Reports your Dart server's errors to Bugstack.
library;

import 'src/client.dart';
import 'src/event.dart';
import 'src/options.dart';

export 'src/client.dart' show BugstackClient, bugstackVersion;
export 'src/event.dart';
export 'src/options.dart';
export 'src/transport.dart';

/// The process-wide entry point.
abstract final class Bugstack {
  static BugstackClient? _client;

  /// The running client, or null before [start].
  static BugstackClient? get client => _client;

  /// Start reporting. Call once, before serving.
  static BugstackClient start(
          [BugstackOptions options = const BugstackOptions()]) =>
      _client = BugstackClient(options);

  /// Report a thrown [error]. True when it was queued.
  static bool capture(Object error,
          [StackTrace? stack, RequestInfo? request]) =>
      _client
          ?.capture(BugstackEvent.fromError(error, stack, request: request)) ??
      false;

  /// Report an event you built. True when it was queued.
  static bool captureEvent(BugstackEvent event) =>
      _client?.capture(event) ?? false;

  /// Wait for queued events to send.
  static Future<bool> flush([Duration timeout = const Duration(seconds: 5)]) =>
      _client?.flush(timeout) ?? Future.value(true);
}
