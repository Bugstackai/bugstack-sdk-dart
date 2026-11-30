// SPDX-License-Identifier: Apache-2.0
import 'package:bugstack/bugstack.dart';
import 'package:bugstack/shelf.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

/// A shelf server whose handler errors are reported to Bugstack.
/// Set BUGSTACK_API_KEY in the environment.
Future<void> main() async {
  Bugstack.start(shelfOptions());
  final handler = const Pipeline()
      .addMiddleware(bugstackMiddleware())
      .addHandler((Request request) {
    if (request.url.path == 'boom') throw StateError('something broke');
    return Response.ok('ok');
  });
  await io.serve(handler, '127.0.0.1', 8080);
}
