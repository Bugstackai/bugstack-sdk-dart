// SPDX-License-Identifier: Apache-2.0
import 'event.dart';
import 'transport.dart';

/// How the SDK is configured. Every value has a default; with none set, the
/// key comes from `BUGSTACK_API_KEY`.
class BugstackOptions {
  static const String defaultEndpoint =
      'https://dashboard.bugstack.ai/api/ingest/sdk';

  /// Falls back to `BUGSTACK_API_KEY`. Without a key nothing is sent.
  final String? apiKey;

  /// Falls back to `BUGSTACK_ENVIRONMENT`, else `production`.
  final String? environment;

  /// The deployed version, e.g. a git SHA. Falls back to `BUGSTACK_RELEASE`.
  final String? release;

  /// Falls back to `BUGSTACK_ENDPOINT`, else Bugstack's.
  final String? endpoint;

  /// Change an event, or return null to drop it.
  final BugstackEvent? Function(BugstackEvent event)? beforeSend;

  /// Log what is sent, and why anything is dropped, to stderr.
  final bool debug;

  /// Set false to send nothing.
  final bool enabled;

  /// The web framework, reported with each event (`shelf`).
  final String framework;

  final Duration dedupWindow;
  final int maxQueue;
  final Duration timeout;

  /// Replaces the HTTP transport (tests).
  final BugstackTransport? transport;

  const BugstackOptions({
    this.apiKey,
    this.environment,
    this.release,
    this.endpoint,
    this.beforeSend,
    this.debug = false,
    this.enabled = true,
    this.framework = '',
    this.dedupWindow = const Duration(minutes: 1),
    this.maxQueue = 100,
    this.timeout = const Duration(seconds: 5),
    this.transport,
  });

  BugstackOptions copyWith({String? framework}) => BugstackOptions(
        apiKey: apiKey,
        environment: environment,
        release: release,
        endpoint: endpoint,
        beforeSend: beforeSend,
        debug: debug,
        enabled: enabled,
        framework: framework ?? this.framework,
        dedupWindow: dedupWindow,
        maxQueue: maxQueue,
        timeout: timeout,
        transport: transport,
      );
}
