import 'dart:async';
import 'dart:convert';

import 'package:bugstack/bugstack.dart';
import 'package:bugstack/shelf.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class Recording implements BugstackTransport {
  final List<Map<String, dynamic>> sent = [];
  final List<String> keys = [];
  final List<int> statuses;
  int calls = 0;

  Recording([this.statuses = const [202]]);

  @override
  Future<int> send(String endpoint, String apiKey, String body) async {
    sent.add(jsonDecode(body) as Map<String, dynamic>);
    keys.add(apiKey);
    final status =
        statuses[calls < statuses.length ? calls : statuses.length - 1];
    calls += 1;
    return status;
  }
}

class QuantityError implements Exception {
  final String raw;
  QuantityError(this.raw);
  @override
  String toString() => 'QuantityError: quantity "$raw" is not a whole number';
}

BugstackClient client(Recording t,
        {BugstackEvent? Function(BugstackEvent)? beforeSend,
        String? release}) =>
    BugstackClient(
      BugstackOptions(
          apiKey: 'bsk_test',
          transport: t,
          beforeSend: beforeSend,
          release: release),
      environment: const {},
    );

StackTrace thrownStack() {
  try {
    int.parse('3.5');
  } catch (_, stack) {
    return stack;
  }
  throw StateError('unreachable');
}

void main() {
  test('sends the type, the message without the type prefix, and the stack',
      () async {
    final t = Recording();
    final c = client(t);
    expect(
        c.capture(BugstackEvent.fromError(QuantityError('3.5'), thrownStack())),
        isTrue);
    expect(await c.flush(), isTrue);
    final body = t.sent.single;
    final error = body['error'] as Map<String, dynamic>;
    expect(error['errorType'], 'QuantityError');
    expect(error['name'], 'QuantityError');
    expect(error['message'], 'quantity "3.5" is not a whole number');
    expect(error['stackTrace'], contains('bugstack_test.dart'));
    expect(error.containsKey('file'), isFalse);
    expect((body['environment'] as Map)['language'], 'dart');
    expect(body['apiKey'], 'bsk_test');
    expect(t.keys.single, 'bsk_test');
  });

  test('a FormatException keeps its message', () {
    Object? caught;
    try {
      int.parse('x');
    } catch (e) {
      caught = e;
    }
    final event = BugstackEvent.fromError(caught!, null);
    expect(event.errorType, 'FormatException');
    expect(event.message, contains('x'));
  });

  test('without a key nothing is sent', () {
    final t = Recording();
    final c =
        BugstackClient(BugstackOptions(transport: t), environment: const {});
    expect(c.enabled, isFalse);
    expect(c.capture(BugstackEvent(errorType: 'X', message: 'y')), isFalse);
    expect(t.sent, isEmpty);
  });

  test('the key, environment and release come from the environment', () async {
    final t = Recording();
    final c = BugstackClient(BugstackOptions(transport: t), environment: const {
      'BUGSTACK_API_KEY': 'bsk_env',
      'BUGSTACK_ENVIRONMENT': 'staging',
      'BUGSTACK_RELEASE': 'abc123',
    });
    c.capture(BugstackEvent(errorType: 'X', message: 'y'));
    await c.flush();
    final body = t.sent.single;
    expect(body['apiKey'], 'bsk_env');
    expect((body['environment'] as Map)['environment'], 'staging');
    expect((body['metadata'] as Map)['release'], 'abc123');
  });

  test('the same error is sent once inside the dedup window', () async {
    final t = Recording();
    final c = client(t);
    final e = BugstackEvent(errorType: 'X', message: 'same');
    expect(c.capture(e), isTrue);
    expect(c.capture(BugstackEvent(errorType: 'X', message: 'same')), isFalse);
    expect(c.capture(BugstackEvent(errorType: 'X', message: 'other')), isTrue);
    await c.flush();
    expect(t.sent, hasLength(2));
  });

  test('beforeSend can change or drop an event', () async {
    final t = Recording();
    final c = client(t, beforeSend: (e) {
      if (e.message == 'drop') return null;
      e.message = 'scrubbed';
      return e;
    });
    expect(c.capture(BugstackEvent(errorType: 'X', message: 'drop')), isFalse);
    expect(c.capture(BugstackEvent(errorType: 'X', message: 'secret')), isTrue);
    await c.flush();
    expect((t.sent.single['error'] as Map)['message'], 'scrubbed');
  });

  test('a 5xx is retried and a 4xx is not', () async {
    final retried = Recording([503, 202]);
    final a = client(retried);
    a.capture(BugstackEvent(errorType: 'X', message: 'y'));
    await a.flush(const Duration(seconds: 10));
    expect(retried.calls, 2);

    final refused = Recording([401]);
    final b = client(refused);
    b.capture(BugstackEvent(errorType: 'X', message: 'y'));
    await b.flush();
    expect(refused.calls, 1);
  });

  test('a long message is capped', () async {
    final t = Recording();
    final c = client(t);
    c.capture(BugstackEvent(errorType: 'X', message: 'a' * 20000));
    await c.flush();
    final message = (t.sent.single['error'] as Map)['message'] as String;
    expect(message.length, BugstackClient.maxMessage + 1);
  });

  group('shelf middleware', () {
    late Recording t;
    setUp(() {
      t = Recording();
      Bugstack.start(
          shelfOptions(BugstackOptions(apiKey: 'bsk_test', transport: t)));
    });

    test('reports a handler that throws, with the route, and rethrows',
        () async {
      final handler = const Pipeline()
          .addMiddleware(bugstackMiddleware(routeOf: (_) => '/orders/<id>'))
          .addHandler((Request r) => throw StateError('order 7 has no lines'));
      await expectLater(handler(Request('GET', Uri.parse('http://x/orders/7'))),
          throwsStateError);
      await Bugstack.flush();
      final body = t.sent.single;
      expect(body['request'],
          {'route': '/orders/<id>', 'method': 'GET', 'statusCode': 500});
      expect((body['error'] as Map)['message'], 'order 7 has no lines');
      expect((body['environment'] as Map)['framework'], 'shelf');
    });

    test(
        'without routeOf the route is the path; a handler that answers is not reported',
        () async {
      final handler = const Pipeline()
          .addMiddleware(bugstackMiddleware())
          .addHandler((Request r) {
        if (r.url.path == 'ok') return Response.ok('fine');
        throw FormatException('bad');
      });
      expect(
          (await handler(Request('GET', Uri.parse('http://x/ok')))).statusCode,
          200);
      await expectLater(handler(Request('POST', Uri.parse('http://x/imports'))),
          throwsFormatException);
      await Bugstack.flush();
      expect((t.sent.single['request'] as Map)['route'], '/imports');
    });
  });
}
