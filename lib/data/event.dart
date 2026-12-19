import 'dart:convert';
import 'dart:math';

/// Event types. Every operation on an item is one event.
abstract final class EventType {
  static const create = 'item.create';
  static const rename = 'item.rename';
  static const move = 'item.move';
  static const schedule = 'item.schedule';
  static const delete = 'item.delete';
  static const restore = 'item.restore';
  static const complete = 'task.complete';
  static const reopen = 'task.reopen';
  static const note = 'note.update';

  /// Only found in journals of earlier versions; settings have no history now.
  static const setting = 'settings.change';
}

/// An immutable record of one operation.
class LogEvent {
  LogEvent({
    required this.id,
    required this.at,
    required this.zone,
    required this.type,
    this.itemId,
    this.data = const {},
  });

  final String id;

  /// When the operation happened (UTC).
  final DateTime at;

  /// The time zone the app was using when the event was recorded.
  final String zone;

  final String type;
  final String? itemId;
  final Map<String, Object?> data;

  static final _random = Random.secure();

  static String newId() => [
    for (var i = 0; i < 10; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The form in which an operation is written in the journal and sent to the
  /// sync server.
  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'tz': zone,
    'type': type,
    'item': itemId,
    'data': data,
  };

  /// Reads a line of an old journal; null if it cannot be understood.
  static LogEvent? tryDecode(String line) {
    final Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      return null;
    }
    return fromJson(json);
  }

  /// Reads the result of [toJson]; null if it cannot be understood.
  static LogEvent? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final at = json['at'];
    final type = json['type'];
    if (id is! String || at is! String || type is! String) return null;
    final time = DateTime.tryParse(at);
    if (time == null) return null;
    final zone = json['tz'];
    final item = json['item'];
    final data = json['data'];
    return LogEvent(
      id: id,
      at: time.toUtc(),
      zone: zone is String ? zone : 'UTC',
      type: type,
      itemId: item is String ? item : null,
      data: data is Map<String, Object?> ? data : const {},
    );
  }
}
