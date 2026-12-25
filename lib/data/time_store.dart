part of 'store.dart';

/// What the timer and the Time page ask of the store and do to it. Like the
/// operations on items, each change is one event, saved before memory is
/// updated, and nothing is logged when nothing changes.
extension TimeStore on Store {
  // ───────────────────────── Queries

  TimeRecord? record(String? id) => id == null ? null : _records[id];

  Iterable<TimeRecord> get _kept =>
      _records.values.where((r) => r.deletedAt == null);

  /// The records the timer is on, the latest started first. There can be more
  /// than one only when devices started them without knowing of each other.
  List<TimeRecord> get runningRecords =>
      _kept.where((r) => r.isRunning).toList()..sort(_latestFirst);

  /// The record the timer controls act on.
  TimeRecord? get activeRecord => runningRecords.firstOrNull;

  /// From the start of [date] to the start of the next day, in the current zone.
  ({DateTime from, DateTime to}) dayBounds(CivilDate date) =>
      (from: zone.instantOf(date, 0), to: zone.instantOf(date.addDays(1), 0));

  /// The records that reach into [date], in order of start.
  List<TimeRecord> recordsOn(CivilDate date) {
    final (:from, :to) = dayBounds(date);
    final current = now;
    return _kept.where((record) {
      if (!record.start.isBefore(to)) return false;
      final end = record.end ?? current;
      // A record with no length still belongs to the day it was made on.
      return end.isAfter(from) || !record.start.isBefore(from);
    }).toList()..sort((a, b) => _latestFirst(b, a));
  }

  /// The time counted on [date].
  Duration timeOn(CivilDate date) {
    final (:from, :to) = dayBounds(date);
    final current = now;
    return recordsOn(
      date,
    ).fold(Duration.zero, (sum, r) => sum + r.activeBetween(from, to, current));
  }

  /// The time counted in the week of [date], which starts on Monday.
  Duration timeInWeekOf(CivilDate date) {
    final monday = date.addDays(1 - date.weekday);
    return [for (var i = 0; i < 7; i++) timeOn(monday.addDays(i))]
        .fold(Duration.zero, (sum, day) => sum + day);
  }

  /// The records linked to [taskId], the latest first.
  List<TimeRecord> recordsOfTask(String taskId) =>
      _kept.where((r) => r.taskIds.contains(taskId)).toList()
        ..sort(_latestFirst);

  /// Records that were deleted, the most recently deleted first.
  List<TimeRecord> get deletedRecords =>
      _records.values.where((r) => r.deletedAt != null).toList()
        ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));

  /// Dates that have time recorded on them.
  Set<CivilDate> get recordedDates {
    final dates = <CivilDate>{};
    for (final record in _kept) {
      final first = CivilDate.of(zone.toWall(record.start));
      var end = record.end ?? now;
      // Ending at midnight does not reach into the next day.
      if (end.isAfter(record.start)) {
        end = end.subtract(const Duration(microseconds: 1));
      }
      final last = CivilDate.of(zone.toWall(end));
      // A timer left running for years would otherwise be listed day by day.
      final days = last.differenceInDays(first).clamp(0, 366);
      for (var i = 0; i <= days; i++) {
        dates.add(first.addDays(i));
      }
    }
    return dates;
  }

  // ───────────────────────── The timer

  /// Starts measuring now. Returns the new record, or null if it was not saved.
  TimeRecord? startTimer({Iterable<String> tasks = const []}) =>
      _create(now, null, tasks);

  bool pauseTimer(String id) {
    final record = _records[id];
    if (record == null || !record.isRunning) return false;
    if (record.isPaused) return true;
    return _track(EventType.timePause, id, {'at': _text(now)});
  }

  bool resumeTimer(String id) {
    final record = _records[id];
    if (record == null || !record.isRunning) return false;
    if (!record.isPaused) return true;
    return _track(EventType.timeResume, id, {'at': _text(now)});
  }

  bool finishTimer(String id) {
    final record = _records[id];
    if (record == null) return false;
    if (!record.isRunning) return true;
    return _track(EventType.timeStop, id, {'at': _text(now)});
  }

  /// Takes back a [finishTimer]; [pausedFrom] is when the record had been
  /// paused, if it was finished while paused.
  bool reopenTimer(String id, {DateTime? pausedFrom}) {
    final record = _records[id];
    if (record == null || record.isRunning) return false;
    return _track(EventType.timeReopen, id, {
      'pausedFrom': ?pausedFrom == null ? null : _text(pausedFrom),
    });
  }

  /// Marks this moment on a running record. Returns the id of the mark, or null.
  String? markMoment(String id) {
    final record = _records[id];
    if (record == null || !record.isRunning) return null;
    final mark = LogEvent.newId();
    final done = _track(EventType.timeMark, id, {
      'mark': mark,
      'at': _text(now),
    });
    return done ? mark : null;
  }

  // ───────────────────────── Changes by hand

  /// Writes down time that was not measured. Returns the new record, or null if
  /// [end] is not after [start] or it was not saved.
  TimeRecord? addRecord(
    DateTime start,
    DateTime end, {
    Iterable<String> tasks = const [],
  }) => end.isAfter(start) ? _create(start, end, tasks) : null;

  /// Corrects the times of a record. What is left out stays. False if the times
  /// do not make sense (see [error] to tell that from a failed write).
  bool adjustRecord(
    String id, {
    DateTime? start,
    DateTime? end,
    List<Pause>? pauses,
  }) {
    final record = _records[id];
    if (record == null) return false;
    final from = start ?? record.start;
    final to = end ?? record.end;
    // A running record must have started, or there is nothing to measure.
    if (to == null ? from.isAfter(now) : !to.isAfter(from)) return false;
    if (pauses != null &&
        pauses.any((p) => p.to != null && !p.to!.isAfter(p.from))) {
      return false;
    }
    final newStart = start != null && start != record.start;
    final newEnd = end != null && end != record.end;
    final newPauses = pauses != null && !listEquals(pauses, record.pauses);
    if (!newStart && !newEnd && !newPauses) return true;
    return _track(EventType.timeAdjust, id, {
      if (newStart) 'start': _text(start),
      if (newEnd) 'end': _text(end),
      if (newPauses) 'pauses': [for (final p in pauses) p.toJson()],
      'from': {
        if (newStart) 'start': _text(record.start),
        if (newEnd) 'end': ?record.end == null ? null : _text(record.end!),
        if (newPauses) 'pauses': [for (final p in record.pauses) p.toJson()],
      },
    });
  }

  /// Changes the time or the label of a flag.
  bool editMark(String id, String markId, {DateTime? at, String? label}) {
    final mark = _markOf(id, markId);
    if (mark == null) return false;
    final next = Mark(markId, at ?? mark.at, label?.trim() ?? mark.label);
    if (next == mark) return true;
    return _track(EventType.timeMark, id, {
      'mark': markId,
      'at': _text(next.at),
      if (next.label.isNotEmpty) 'label': next.label,
      'from': mark.toJson(),
    });
  }

  bool removeMark(String id, String markId) {
    final mark = _markOf(id, markId);
    if (mark == null) return false;
    return _track(EventType.timeUnmark, id, {
      'mark': markId,
      'at': _text(mark.at),
    });
  }

  bool linkTask(String id, String taskId) {
    final record = _records[id];
    if (record == null || _items[taskId]?.kind != ItemKind.task) return false;
    if (record.taskIds.contains(taskId)) return true;
    return _track(EventType.timeLink, id, {'task': taskId});
  }

  bool unlinkTask(String id, String taskId) {
    final record = _records[id];
    if (record == null) return false;
    if (!record.taskIds.contains(taskId)) return true;
    return _track(EventType.timeUnlink, id, {'task': taskId});
  }

  /// As [Store.setNote], for a time record.
  bool setRecordNote(String id, String text, {int? restoredFrom}) {
    final record = _records[id];
    if (record == null) return false;
    if (record.note == text) return true;
    return _track(EventType.timeNote, id, {
      'text': text,
      'restoredFrom': ?restoredFrom,
    });
  }

  /// Soft delete, as for items.
  bool deleteRecord(String id) {
    final record = _records[id];
    if (record == null) return false;
    if (record.deletedAt != null) return true;
    return _track(EventType.timeDelete, id);
  }

  bool restoreRecord(String id) {
    final record = _records[id];
    if (record == null || record.deletedAt == null) return false;
    return _track(EventType.timeRestore, id);
  }

  // ───────────────────────── Internals

  static int _latestFirst(TimeRecord a, TimeRecord b) {
    final byStart = b.start.compareTo(a.start);
    return byStart != 0 ? byStart : b.id.compareTo(a.id);
  }

  static String _text(DateTime instant) => instant.toUtc().toIso8601String();

  Mark? _markOf(String id, String markId) =>
      _records[id]?.marks.where((m) => m.id == markId).firstOrNull;

  TimeRecord? _create(DateTime start, DateTime? end, Iterable<String> tasks) {
    final linked = [
      for (final task in tasks.toSet())
        if (_items[task]?.kind == ItemKind.task) task,
    ];
    final id = LogEvent.newId();
    final written = _track(EventType.timeCreate, id, {
      'start': _text(start),
      'end': ?end == null ? null : _text(end),
      if (linked.isNotEmpty) 'tasks': linked,
    });
    return written ? _records[id] : null;
  }

  bool _track(String type, String id, [Map<String, Object?> data = const {}]) {
    final event = _event(type, id, data);
    final next = rules.applyTimeEvent(_records, event);
    if (next == null || !_write(() => _storage.saveRecord(event, next))) {
      return false;
    }
    _records[id] = next;
    _committed(event);
    return true;
  }
}
