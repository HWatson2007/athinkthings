import 'dart:convert';
import 'dart:math';

/// Event types. Every operation on an item or a time record is one event.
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

  // Time records. Their ids take the place of the item's in an event.
  static const timeCreate = 'time.create';
  static const timePause = 'time.pause';
  static const timeResume = 'time.resume';
  static const timeStop = 'time.stop';

  /// Takes back a stop.
  static const timeReopen = 'time.reopen';

  /// Corrects the start, the end or the pauses by hand.
  static const timeAdjust = 'time.adjust';
  static const timeMark = 'time.mark';
  static const timeUnmark = 'time.unmark';
  static const timeLink = 'time.link';
  static const timeUnlink = 'time.unlink';
  static const timeNote = 'time.note';
  static const timeDelete = 'time.delete';
  static const timeRestore = 'time.restore';

  /// Only found in journals of earlier versions; settings have no history now.
  static const setting = 'settings.change';

  /// Whether an event of this type saves a revision of a note.
  static bool isNote(String type) => type == note || type == timeNote;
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

  /// The item or time record the operation was made on.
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
