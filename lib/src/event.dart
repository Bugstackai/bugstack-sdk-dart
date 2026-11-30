// SPDX-License-Identifier: Apache-2.0
/// The request an error happened in. `route` is the route the request
/// matched (`/api/orders/<id>`) when the framework knows it, else the path.
class RequestInfo {
  final String? route;
  final String? method;
  final int? status;

  const RequestInfo({this.route, this.method, this.status});
}

/// One error, as it is sent.
class BugstackEvent {
  /// The error's type (`FormatException`, `StateError`, your own class).
  String errorType;

  /// What went wrong: the error's `toString()`, without the type prefix.
  String message;

  /// The stack trace as Dart prints it.
  String stackTrace;

  RequestInfo? request;

  /// Extra string values sent with the event.
  final Map<String, String> metadata;

  BugstackEvent({
    required this.errorType,
    required this.message,
    this.stackTrace = '',
    this.request,
    Map<String, String>? metadata,
  }) : metadata = metadata ?? {};

  /// An event for a thrown [error] and its [stack].
  factory BugstackEvent.fromError(Object error, StackTrace? stack,
      {RequestInfo? request}) {
    final type = error.runtimeType.toString();
    return BugstackEvent(
      errorType: type,
      message: describe(error, type),
      stackTrace: stack?.toString() ?? '',
      request: request,
    );
  }

  /// The same error from the same place is one key.
  String get dedupKey {
    final firstFrame = stackTrace
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return '$errorType|$message|$firstFrame|${request?.route ?? ''}';
  }

  /// `toString()` with a leading `Type: ` or `Exception: ` dropped, so the
  /// message does not repeat the type.
  static String describe(Object error, String type) {
    var s = '';
    try {
      s = error.toString();
    } catch (_) {
      return type;
    }
    for (final prefix in ['$type: ', 'Exception: ', 'Bad state: ']) {
      if (s.startsWith(prefix)) return s.substring(prefix.length);
    }
    return s.isEmpty ? type : s;
  }
}
