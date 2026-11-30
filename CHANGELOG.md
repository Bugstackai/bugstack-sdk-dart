# Changelog

## 1.0.0

First release.

- `package:bugstack/bugstack.dart`: `Bugstack.start`, `capture(error, stack)`,
  `captureEvent`, `flush`; `BugstackEvent.fromError` (the error's type, its
  message and its stack trace); `beforeSend`; dedup of the same error for a
  minute; a bounded queue; retries on 5xx, 429 and network errors. `dart:io`
  only.
- `package:bugstack/shelf.dart`: `bugstackMiddleware` reports a request whose
  handler throws, with its route, and rethrows.

Replaces the unreleased 0.1.0 work, which is kept in this repository's history.
