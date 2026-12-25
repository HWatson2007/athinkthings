/// Time records: stretches of time that were measured by the timer or written
/// down afterwards. Every instant is UTC; screens show them in the app's zone.
library;

/// A stretch inside a record that does not count, from pausing to going on.
class Pause {
  const Pause(this.from, [this.to]);

  final DateTime from;

  /// Null while the record is paused.
  final DateTime? to;

  Map<String, Object?> toJson() => {
    'from': from.toUtc().toIso8601String(),
    'to': ?to?.toUtc().toIso8601String(),
  };

  static Pause? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = parseInstant(json['from']);
    return from == null ? null : Pause(from, parseInstant(json['to']));
  }

  @override
  bool operator ==(Object other) =>
      other is Pause && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// A moment marked with the flag while a record was running.
class Mark {
  const Mark(this.id, this.at, [this.label = '']);

  final String id;
  final DateTime at;
  final String label;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    if (label.isNotEmpty) 'label': label,
  };

  static Mark? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final at = parseInstant(json['at']);
    if (id is! String || at == null) return null;
    final label = json['label'];
    return Mark(id, at, label is String ? label : '');
  }

  @override
  bool operator ==(Object other) =>
      other is Mark && other.id == id && other.at == at && other.label == label;

  @override
  int get hashCode => Object.hash(id, at, label);
}

/// An instant as written by [DateTime.toIso8601String], or null.
DateTime? parseInstant(Object? text) =>
    text is String ? DateTime.tryParse(text)?.toUtc() : null;

/// Current state of a time record.
///
/// The lists are never changed in place, only replaced, so that a [copy] can
/// share them.
class TimeRecord {
  TimeRecord({
    required this.id,
    required this.createdAt,
    required this.start,
    this.end,
  }) : updatedAt = createdAt;

  final String id;
  final DateTime createdAt;

  DateTime start;

  /// Null while the timer runs.
  DateTime? end;

  /// In order of start.
  List<Pause> pauses = const [];

  /// In order of time.
  List<Mark> marks = const [];

  /// The tasks the time was spent on, in the order they were linked.
  List<String> taskIds = const [];

  String note = '';
  DateTime updatedAt;
  DateTime? deletedAt;

  /// A separate record in the same state.
  TimeRecord copy() =>
      TimeRecord(id: id, createdAt: createdAt, start: start, end: end)
        ..pauses = pauses
        ..marks = marks
        ..taskIds = taskIds
        ..note = note
        ..updatedAt = updatedAt
        ..deletedAt = deletedAt;

  bool get isRunning => end == null;

  /// The pause that has not been ended, if any.
  Pause? get openPause => pauses.where((p) => p.to == null).firstOrNull;

  bool get isPaused => isRunning && openPause != null;

  /// The time counted inside the window from [from] to [to], with [now] as the
  /// end of a running record.
  ///
  /// Pauses are clipped to the record and may overlap, as they can after a time
  /// is corrected or after devices are merged.
  Duration activeBetween(DateTime from, DateTime to, DateTime now) {
    final first = from.isAfter(start) ? from : start;
    final last = _earlier(to, end ?? now);
    if (!last.isAfter(first)) return Duration.zero;
    var idle = Duration.zero;
    // How far pauses have been counted.
    var counted = first;
    for (final pause in pauses) {
      final begin = pause.from.isAfter(counted) ? pause.from : counted;
      final stop = _earlier(pause.to ?? last, last);
      if (!stop.isAfter(begin)) continue;
      idle += stop.difference(begin);
      counted = stop;
    }
    return last.difference(first) - idle;
  }

  /// The time counted so far.
  Duration active(DateTime now) => activeBetween(start, end ?? now, now);

  /// The time not counted, between the start and the end.
  Duration paused(DateTime now) {
    final span = (end ?? now).difference(start);
    return span.isNegative ? Duration.zero : span - active(now);
  }

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}
