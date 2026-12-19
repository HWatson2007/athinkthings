import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A sync server in this process, keeping to the same rules as the Worker in
/// `server/`, that can be told to misbehave and notes what it was asked.
class FakeServer {
  FakeServer._(this._http, this.token) {
    _http.listen(_handle);
  }

  static const goodToken = 'a-token-for-the-tests-only';

  static Future<FakeServer> start({String token = goodToken}) async =>
      FakeServer._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        token,
      );

  final HttpServer _http;
  final String token;

  /// What it holds as sent over the wire, in the order received: the position
  /// plus one is the number that tells where to go on from.
  final events = <Map<String, Object?>>[];

  /// The number of operations in each POST.
  final pushSizes = <int>[];

  /// The `after` of each GET.
  final pullAfter = <int>[];

  /// Answers every request with this status instead.
  int? failWith;

  /// Answers every GET with this instead.
  Object? pullOverride;

  /// While set, a POST is taken in but not answered until this completes.
  Completer<void>? holdAnswers;

  int get port => _http.port;

  String get address => 'http://127.0.0.1:$port';

  Future<void> close() => _http.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    Future<void> send(int status, Object? body) async {
      response.statusCode = status;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(body));
      await response.close();
    }

    if (failWith != null) return send(failWith!, {'error': 'Down for now'});
    if (request.headers.value('authorization') != 'Bearer $token') {
      return send(401, {'error': 'Wrong token'});
    }
    if (request.uri.path != '/events') return send(404, {'error': 'Not found'});

    if (request.method == 'GET') {
      final after = int.parse(request.uri.queryParameters['after'] ?? '0');
      final limit = int.parse(request.uri.queryParameters['limit'] ?? '100');
      pullAfter.add(after);
      if (pullOverride != null) return send(200, pullOverride);
      final count = limit < 200 ? limit : 200;
      final page = events.skip(after).take(count).toList();
      return send(200, {
        'events': page,
        'next': after + page.length,
        'more': events.length > after + page.length,
      });
    }

    final body = jsonDecode(await utf8.decoder.bind(request).join());
    final sent = (body as Map)['events'] as List;
    if (sent.isEmpty || sent.length > 40) {
      return send(400, {'error': 'Send between 1 and 40 events'});
    }
    pushSizes.add(sent.length);
    final held = {for (final e in events) e['id']};
    var added = 0;
    for (final event in sent) {
      if (held.add((event as Map)['id'])) {
        events.add(event.cast<String, Object?>());
        added++;
      }
    }
    await holdAnswers?.future;
    return send(200, {'added': added});
  }
}
