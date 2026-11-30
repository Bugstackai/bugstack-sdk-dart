// SPDX-License-Identifier: Apache-2.0
/// A shelf middleware that reports every request whose handler throws.
library;

import 'package:shelf/shelf.dart';

import 'bugstack.dart';

/// Reports an error a handler throws, with its stack and the request's route,
/// then rethrows it so the server answers as it would have.
///
/// `routeOf` names the route a request matched (`/api/orders/<id>`); without
/// it the route is the request's path. A [HijackException] is shelf's own
/// control flow and passes through unreported.
Middleware bugstackMiddleware({String Function(Request request)? routeOf}) {
  return (Handler inner) {
    return (Request request) async {
      try {
        return await inner(request);
      } on HijackException {
        rethrow;
      } catch (error, stack) {
        String route;
        try {
          route = routeOf?.call(request) ?? '/${request.url.path}';
        } catch (_) {
          route = '/${request.url.path}';
        }
        Bugstack.capture(error, stack,
            RequestInfo(route: route, method: request.method, status: 500));
        rethrow;
      }
    };
  };
}

/// Options for a shelf server: [BugstackOptions] with `framework: 'shelf'`.
BugstackOptions shelfOptions(
        [BugstackOptions options = const BugstackOptions()]) =>
    options.copyWith(framework: 'shelf');
