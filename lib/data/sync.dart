/// Keeps this device and the sync server in step: sends the operations made
/// here and takes in those made on other devices.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'event.dart';
import 'storage.dart';
import 'store.dart';

/// Operations in one request. The server takes no more.
const _pushBatch = 40;

/// Operations asked for in one request.
const _pullPage = 200;

/// Something wrong that the user can be told about, in a sentence.
class SyncError implements Exception {
  SyncError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where to sync to: the address of the server and the secret that opens it.
class ServerSettings {
  ServerSettings._(this.url, this.token);

  /// Checks what the user typed. Throws [SyncError] saying what is wrong.
  factory ServerSettings.parse(String address, String token) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !{'https', 'http'}.contains(uri.scheme)) {
      throw SyncError(
        'Enter the address of the server, like https://name.workers.dev',
      );
    }
    final onThisMachine = {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
    if (uri.scheme == 'http' && !onThisMachine) {
      throw SyncError(
        'Use an https address, so the token is not sent in clear.',
      );
    }
    if (uri.hasQuery || uri.hasFragment) {
      throw SyncError('The address cannot have a ? or # in it.');
    }

    final secret = token.trim();
    if (secret.length < 16) {
      throw SyncError('The token must be at least 16 characters long.');
    }
    if (!RegExp(r'^[\x21-\x7e]+$').hasMatch(secret)) {
      throw SyncError('The token can only have visible ASCII characters.');
    }
    return ServerSettings._(
      uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), '')),
      secret,
    );
  }

  final Uri url;
  final String token;

  Uri get events => url.replace(path: '${url.path}/events');
}

enum SyncPhase { off, idle, syncing, failed }

/// Runs syncing for one device. Operations are sent soon after they are made,
/// and the server is asked for new ones every [interval] and when asked to
/// [syncNow]. A failure is shown in [error] and tried again at the next time;
/// nothing is lost, since what is not sent stays marked as not sent.
class SyncService extends ChangeNotifier {
  SyncService({
    required Store store,
    required Storage storage,
    DateTime Function()? clock,
    this.interval = const Duration(seconds: 30),
    this.delay = const Duration(seconds: 1),
    this.timeout = const Duration(seconds: 20),
  }) : _store = store,
       _storage = storage,
       _clock = clock ?? DateTime.now {
    _config = _readConfig();
    _pending = storage.unpushedCount();
    store.addListener(_onStoreChanged);
  }

  final Store _store;
  final Storage _storage;
  final DateTime Function() _clock;

  /// How often the server is asked for what others have done.
  final Duration interval;

  /// How long after a change it is sent, so that a burst goes in one go.
  final Duration delay;

  /// How long to wait for the server in each step.
  final Duration timeout;

  ServerSettings? _config;
  Future<void>? _running;
  bool _again = false;
  bool _failed = false;
  bool _disposed = false;
  String? _error;
  DateTime? _lastSynced;
  int _pending = 0;
  Timer? _timer;
  Timer? _soon;

  ServerSettings? get config => _config;

  SyncPhase get phase => _config == null
      ? SyncPhase.off
      : _running != null
      ? SyncPhase.syncing
      : _failed
      ? SyncPhase.failed
      : SyncPhase.idle;

  /// What went wrong the last time, or null.
  String? get error => _error;

  /// When the last sync completed.
  DateTime? get lastSynced => _lastSynced;

  /// Operations made here that the server is not known to have.
  int get pending => _pending;

  /// Starts syncing every [interval], and once now.
  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => syncNow());
    syncNow();
  }

  /// Syncs to the server given, and goes on doing so. Throws [SyncError] if
  /// the address or token is not valid; whether the server accepts them is
  /// found out by the sync, and shown in [error].
  Future<void> configure(String address, String token) {
    final next = ServerSettings.parse(address, token);
    try {
      if (_config?.url != next.url) {
        // Another server has none of what the last one was given.
        _storage.forgetPushed();
        _storage.saveSetting(SettingKey.syncCursor, null);
      }
      _storage.saveSetting(SettingKey.syncUrl, next.url.toString());
      _storage.saveSetting(SettingKey.syncToken, next.token);
    } on StorageException catch (error) {
      throw SyncError('Could not save the settings: $error');
    }
    _config = next;
    _failed = false;
    _error = null;
    _pending = _storage.unpushedCount();
    _notify();
    return syncNow();
  }

  /// Stops syncing and forgets the server. What is on this device stays.
  void turnOff() {
    _storage.saveSetting(SettingKey.syncUrl, null);
    _storage.saveSetting(SettingKey.syncToken, null);
    _storage.saveSetting(SettingKey.syncCursor, null);
    _storage.forgetPushed();
    _config = null;
    _failed = false;
    _error = null;
    _soon?.cancel();
    _pending = _storage.unpushedCount();
    _notify();
  }

  /// Sends and takes in what there is. A request made while one is running
  /// makes it go round once more.
  Future<void> syncNow() {
    if (_config == null) return Future.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final done = _run().whenComplete(() {
      _running = null;
      _notify();
    });
    _running = done;
    _notify();
    return done;
  }

  @override
  void dispose() {
    _disposed = true;
    // A run that is still going sees this and stops.
    _config = null;
    _timer?.cancel();
    _soon?.cancel();
    _store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  ServerSettings? _readConfig() {
    final url = _storage.setting(SettingKey.syncUrl);
    final token = _storage.setting(SettingKey.syncToken);
    if (url == null || token == null) return null;
    try {
      return ServerSettings.parse(url, token);
    } on SyncError {
      return null;
    }
  }

  void _onStoreChanged() {
    if (_config == null) return;
    final pending = _storage.unpushedCount();
    if (pending != _pending) {
      _pending = pending;
      _notify();
    }
    if (pending == 0) return;
    if (_running != null) {
      _again = true;
    } else {
      _soon?.cancel();
      _soon = Timer(delay, syncNow);
    }
  }

  Future<void> _run() async {
    do {
      _again = false;
      final config = _config;
      if (config == null) return;
      try {
        await _push(config);
        await _pull(config);
        if (!identical(config, _config)) continue;
        _failed = false;
        _error = null;
        _lastSynced = _clock();
      } catch (error) {
        if (!identical(config, _config)) continue;
        _failed = true;
        _error = _describe(error);
        // Trying again at once would meet the same problem.
        return;
      }
    } while (_again);
  }

  Future<void> _push(ServerSettings config) async {
    String? last;
    while (identical(config, _config)) {
      final batch = _storage.unpushed(_pushBatch);
      _pending = _storage.unpushedCount();
      _notify();
      if (batch.isEmpty) return;
      // Sending the same operations again would never end.
      if (batch.first.id == last) {
        throw SyncError('Could not note what was sent.');
      }
      last = batch.first.id;

      await _send(config, 'POST', config.events, {
        'events': [for (final event in batch) event.toJson()],
      });
      // Sync was turned off or pointed elsewhere meanwhile; what was sent went
      // to a server this no longer talks to, and the next one has not got it.
      if (!identical(config, _config)) return;
      _storage.markPushed([for (final event in batch) event.id]);
    }
  }

  Future<void> _pull(ServerSettings config) async {
    var cursor =
        int.tryParse(_storage.setting(SettingKey.syncCursor) ?? '') ?? 0;
    while (identical(config, _config)) {
      final page = await _send(
        config,
        'GET',
        config.events.replace(
          queryParameters: {'after': '$cursor', 'limit': '$_pullPage'},
        ),
      );
      if (!identical(config, _config)) return;

      if (page is! Map<String, Object?> ||
          page['events'] is! List ||
          page['next'] is! int ||
          page['more'] is! bool) {
        throw SyncError('The server sent something this app does not know.');
      }
      final events = <LogEvent>[];
      for (final json in page['events'] as List) {
        final event = LogEvent.fromJson(json);
        // Skipping it would lose it for good, so stop and say so.
        if (event == null) {
          throw SyncError(
            'The server sent an operation this app cannot read. '
            'Is this app out of date?',
          );
        }
        events.add(event);
      }
      final next = page['next'] as int;
      final more = page['more'] as bool;
      if (more && next <= cursor) {
        throw SyncError('The server did not say where to go on from.');
      }

      if (events.isNotEmpty && _store.merge(events) == null) {
        // The position is left where it was, so these are asked for again.
        throw SyncError('Could not save what the server sent. ${_store.error}');
      }
      cursor = next;
      _storage.saveSetting(SettingKey.syncCursor, '$cursor');
      if (!more) return;
    }
  }

  /// The server's answer to a request, decoded from JSON.
  Future<Object?> _send(
    ServerSettings config,
    String method,
    Uri uri, [
    Object? body,
  ]) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw SyncError(_refusal(response.statusCode, text));
      }
      return jsonDecode(text);
    } finally {
      client.close(force: true);
    }
  }

  static String _refusal(int status, String body) {
    if (status == 401) return 'The server did not accept the token.';
    String? reason;
    try {
      final json = jsonDecode(body);
      if (json is Map && json['error'] is String) {
        reason = json['error'] as String;
      }
    } on FormatException {
      // Not from our server.
    }
    return reason == null
        ? 'The server answered $status. Is the address right?'
        : 'The server refused: $reason';
  }

  static String _describe(Object error) => switch (error) {
    SyncError() => error.message,
    SocketException() => 'Could not reach the server.',
    TimeoutException() => 'The server did not answer in time.',
    TlsException() => 'Could not make a secure connection to the server.',
    HttpException(:final message) => 'The connection failed: $message',
    FormatException() =>
      'The server sent something unreadable. Is the address right?',
    StorageException() => 'Could not read or write the data: $error',
    _ => 'Syncing failed: $error',
  };
}
