// SPDX-License-Identifier: Apache-2.0
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'event.dart';
import 'options.dart';
import 'transport.dart';

/// The version this package reports in every event.
const String bugstackVersion = '1.0.0';

/// Builds payloads and sends them in order, one at a time. Never throws into
/// the application: every failure is dropped (and logged when `debug` is on).
class BugstackClient {
  static const int maxMessage = 16000;
  static const int maxStack = 128000;
  static const int _maxAttempts = 3;

  final String? apiKey;
  final String endpoint;
  final String environmentName;
  final String? release;
  final bool enabled;
  final BugstackOptions _options;
  final BugstackTransport _transport;
  final Map<String, DateTime> _lastSent = {};
  Future<void> _tail = Future<void>.value();
  int _pending = 0;

  BugstackClient(BugstackOptions options, {Map<String, String>? environment})
      : this._(options, environment ?? Platform.environment);

  BugstackClient._(BugstackOptions options, Map<String, String> env)
      : apiKey = _present(options.apiKey) ?? _present(env['BUGSTACK_API_KEY']),
        endpoint = _present(options.endpoint) ??
            _present(env['BUGSTACK_ENDPOINT']) ??
            BugstackOptions.defaultEndpoint,
        environmentName = _present(options.environment) ??
            _present(env['BUGSTACK_ENVIRONMENT']) ??
            'production',
        release =
            _present(options.release) ?? _present(env['BUGSTACK_RELEASE']),
        enabled = options.enabled &&
            (_present(options.apiKey) ?? _present(env['BUGSTACK_API_KEY'])) !=
                null,
        _options = options,
        _transport =
            options.transport ?? HttpTransport(timeout: options.timeout) {
    _debugLog('enabled=$enabled endpoint=$endpoint');
  }

  static String? _present(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// Number of events queued and not yet sent.
  int get pending => _pending;

  /// Queue one event. True when queued; false when disabled, dropped or
  /// deduplicated.
  bool capture(BugstackEvent input) {
    try {
      if (!enabled) return false;
      var event = input;
      final now = DateTime.now();
      final last = _lastSent[event.dedupKey];
      if (last != null && now.difference(last) < _options.dedupWindow) {
        _debugLog(
            'dropped a repeat of ${event.errorType} inside the dedup window');
        return false;
      }
      if (_pending >= _options.maxQueue) {
        _debugLog(
            'queue full (${_options.maxQueue}); dropped ${event.errorType}');
        return false;
      }
      if (_lastSent.length > 1000) _lastSent.clear();
      _lastSent[event.dedupKey] = now;

      final rel = release;
      if (rel != null) event.metadata['release'] = rel;
      final hook = _options.beforeSend;
      if (hook != null) {
        final edited = hook(event);
        if (edited == null) {
          _debugLog('beforeSend dropped ${event.errorType}');
          return false;
        }
        event = edited;
      }
      final body = jsonEncode(payload(event));
      _pending += 1;
      _tail = _tail.then((_) => _send(body)).whenComplete(() => _pending -= 1);
      return true;
    } catch (e) {
      _debugLog('could not queue an event: $e');
      return false;
    }
  }

  /// Wait for queued events to send. True when the queue drained in time.
  Future<bool> flush([Duration timeout = const Duration(seconds: 5)]) async {
    try {
      await _tail.timeout(timeout);
      return true;
    } on TimeoutException {
      return false;
    }
  }

  /// The JSON body for one event.
  Map<String, Object?> payload(BugstackEvent event) {
    final body = <String, Object?>{
      'apiKey': apiKey,
      'error': {
        'message': _cap(event.message, maxMessage),
        'name': event.errorType,
        'errorType': event.errorType,
        // No `file` / `function`: ingest turns them into one line-less frame.
        'stackTrace': _cap(event.stackTrace, maxStack),
      },
      'environment': {
        'language': 'dart',
        'languageVersion': Platform.version.split(' ').first,
        'framework': _options.framework,
        'frameworkVersion': '',
        'os': Platform.operatingSystem,
        'sdkVersion': bugstackVersion,
        'environment': environmentName,
      },
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    };
    final r = event.request;
    if (r != null) {
      body['request'] = {
        if (r.route != null) 'route': r.route,
        if (r.method != null) 'method': r.method,
        if (r.status != null) 'statusCode': r.status,
      };
    }
    if (event.metadata.isNotEmpty) body['metadata'] = event.metadata;
    return body;
  }

  Future<void> _send(String body) async {
    var backoff = const Duration(milliseconds: 500);
    for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
      try {
        final status = await _transport.send(endpoint, apiKey ?? '', body);
        if (status >= 200 && status < 300) {
          _debugLog('sent ($status)');
          return;
        }
        if (status != 429 && status < 500) {
          // A 4xx is the server refusing this event (a bad key, a bad
          // payload): retrying cannot help.
          _debugLog('refused ($status); not retried');
          return;
        }
        _debugLog('attempt $attempt answered $status');
      } catch (e) {
        _debugLog('attempt $attempt failed: $e');
      }
      if (attempt < _maxAttempts) {
        await Future<void>.delayed(backoff);
        backoff *= 2;
      }
    }
    _debugLog('gave up after $_maxAttempts attempts');
  }

  static String _cap(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max)}…';

  void _debugLog(String message) {
    if (_options.debug) stderr.writeln('[bugstack] $message');
  }
}
