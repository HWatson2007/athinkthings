part of 'store.dart';

/// What the timer and the Time page ask of the store and do to it. Like the
/// operations on items, each change is one event, saved before memory is
/// updated, and nothing is logged when nothing changes.
extension TimeStore on Store {
  // ───────────────────────── Queries

  TimeRecord? record(String? id) => id == null ? null : _records[id];

  Iterable<TimeRecord> get _kept =>
      _records.values.where((r) => r.deletedAt == null);

  /// The records that have not been finished: the one being measured, then the
  /// paused ones, the last to be left first. More than one can be measured at
  /// once only when devices started them without knowing of each other.
  List<TimeRecord> get runningRecords =>
      _kept.where((r) => r.isRunning).toList()..sort(_currentFirst);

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
  //
  // One record is measured at a time: whatever starts the timer on a record
  // pauses it on the others, each pause being an event of its own.

  /// Starts measuring now. Returns the new record, or null if it was not saved.
  TimeRecord? startTimer({Iterable<String> tasks = const []}) {
    final at = now;
    return _pauseAll(at) ? _create(at, null, tasks) : null;
  }

  bool pauseTimer(String id) {
    final record = _records[id];
    if (record == null || !record.isRunning) return false;
    if (record.isPaused) return true;
    return _track(EventType.timePause, id, {'at': _text(now)});
  }

  /// Goes on with a record, or, if devices left several being measured, keeps
  /// to this one.
  bool resumeTimer(String id) {
    final record = _records[id];
    if (record == null || !record.isRunning) return false;
    final at = now;
    if (!_pauseAll(at, except: id)) return false;
    if (!record.isPaused) return true;
    return _track(EventType.timeResume, id, {'at': _text(at)});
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
    final reopened = _track(EventType.timeReopen, id, {
      'pausedFrom': ?pausedFrom == null ? null : _text(pausedFrom),
    });
    return reopened && _yield(id);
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
    return _track(EventType.timeRestore, id) && _yield(id);
  }

  // ───────────────────────── Internals

  static int _latestFirst(TimeRecord a, TimeRecord b) {
    final byStart = b.start.compareTo(a.start);
    return byStart != 0 ? byStart : b.id.compareTo(a.id);
  }

  static int _currentFirst(TimeRecord a, TimeRecord b) {
    final pausedA = a.openPause?.from;
    final pausedB = b.openPause?.from;
    if (pausedA == null || pausedB == null) {
      if (pausedA != null) return 1;
      if (pausedB != null) return -1;
      return _latestFirst(a, b);
    }
    final byPause = pausedB.compareTo(pausedA);
    return byPause != 0 ? byPause : _latestFirst(a, b);
  }

  static bool _isMeasured(TimeRecord record) =>
      record.isRunning && !record.isPaused;

  /// Pauses every record that is being measured but [except]. False if a pause
  /// was not saved.
  bool _pauseAll(DateTime at, {String? except}) {
    for (final record in runningRecords) {
      if (record.id == except || !_isMeasured(record)) continue;
      if (!_track(EventType.timePause, record.id, {'at': _text(at)})) {
        return false;
      }
    }
    return true;
  }

  /// A record that comes back does not take the timer from another: if one is
  /// being measured, the one that came back waits.
  bool _yield(String id) {
    if (!_isMeasured(_records[id]!)) return true;
    if (!runningRecords.any((r) => r.id != id && _isMeasured(r))) return true;
    return _track(EventType.timePause, id, {'at': _text(now)});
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
