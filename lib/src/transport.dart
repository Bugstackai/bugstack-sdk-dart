// SPDX-License-Identifier: Apache-2.0
import 'dart:convert';
import 'dart:io';

/// Sends one JSON body and answers the HTTP status. Throws on a network error.
abstract class BugstackTransport {
  Future<int> send(String endpoint, String apiKey, String body);
}

/// The default transport, on `dart:io`'s HttpClient.
class HttpTransport implements BugstackTransport {
  final Duration timeout;
  final HttpClient _client;

  HttpTransport({this.timeout = const Duration(seconds: 5)})
      : _client = HttpClient()..connectionTimeout = timeout;

  @override
  Future<int> send(String endpoint, String apiKey, String body) async {
    final request = await _client.postUrl(Uri.parse(endpoint)).timeout(timeout);
    request.headers.contentType = ContentType.json;
    request.headers.set('X-BugStack-API-Key', apiKey);
    request.add(utf8.encode(body));
    final response = await request.close().timeout(timeout);
    await response.drain<void>();
    return response.statusCode;
  }
}
