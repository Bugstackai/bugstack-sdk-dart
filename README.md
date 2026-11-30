# Bugstack Dart SDK

Reports your Dart server's errors to [Bugstack](https://bugstack.ai), which
finds the cause in your repository and opens a pull request with the fix.

```sh
dart pub add bugstack
```

- `package:bugstack/bugstack.dart`: the core, on `dart:io` only.
- `package:bugstack/shelf.dart`: a shelf middleware that reports every request
  whose handler throws.

Dart 3.4 or later. Set `BUGSTACK_API_KEY` in the environment.

## shelf

```dart
import 'package:bugstack/bugstack.dart';
import 'package:bugstack/shelf.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  Bugstack.start(shelfOptions());
  final handler = const Pipeline()
      .addMiddleware(bugstackMiddleware())
      .addHandler(router.call);
  await io.serve(handler, '0.0.0.0', 8080);
}
```

The middleware reports the error with its stack trace and rethrows it, so the
server answers exactly as it did before. The route sent is the request's path;
pass `routeOf` to send the route your router matched instead
(`bugstackMiddleware(routeOf: (req) => ...)`). Add it outside any middleware
that turns errors into responses, or that middleware answers first and nothing
is thrown.

## Anywhere

```dart
import 'package:bugstack/bugstack.dart';

Bugstack.start();   // or Bugstack.start(BugstackOptions(...))

try {
  importOrders(file);
} catch (error, stack) {
  Bugstack.capture(error, stack);
  rethrow;
}

Bugstack.captureEvent(BugstackEvent(errorType: 'CarrierTimeout', message: 'no answer in 30 s'));
await Bugstack.flush();
```

| `BugstackOptions` | Default | |
|---|---|---|
| `apiKey` | `BUGSTACK_API_KEY` | Without a key nothing is sent and the app runs as before. |
| `environment` | `BUGSTACK_ENVIRONMENT`, else `production` | |
| `release` | `BUGSTACK_RELEASE` | The deployed version, e.g. a git SHA. |
| `endpoint` | `BUGSTACK_ENDPOINT`, else Bugstack's | |
| `beforeSend` | null | Change an event, or return null to drop it. |
| `debug` | `false` | Log what is sent, and why anything is dropped, to stderr. |

## How it sends

Each event carries the error's type, its message, its stack trace, and the
route, method and status, POSTed in order with your key in the
`X-BugStack-API-Key` header. A 5xx, a 429 or a network error is retried twice;
a 4xx is not. The same error from the same place is sent once a minute. Nothing
it does throws into your application.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
