/// The rules that turn an operation into a change to an item or a time record.
library;

import 'event.dart';
import 'item.dart';
import 'time_record.dart';

/// The item as it is after [event], or null if the event does not apply.
/// [items] is not changed.
Item? applyEvent(Map<String, Item> items, LogEvent event) {
  final id = event.itemId;
  if (id == null) return null;
  final data = event.data;

  if (event.type == EventType.create) {
    final kind = ItemKind.values.asNameMap()[data['kind']];
    final title = data['title'];
    final parent = data['parent'];
    if (kind == null || title is! String || items.containsKey(id)) return null;
    return Item(
      id: id,
      kind: kind,
      title: title,
      createdAt: event.at,
      // Items are never removed, so this is the creation sequence.
      order: items.length,
      parentId: parent is String && items.containsKey(parent) ? parent : null,
      schedule: Schedule.fromJson(data['schedule']),
    );
  }

  final item = items[id]?.copy();
  if (item == null) return null;
  switch (event.type) {
    case EventType.rename:
      final title = data['title'];
      if (title is! String) return null;
      item.title = title;
    case EventType.move:
      final parent = data['parent'];
      if (parent is String &&
          (!items.containsKey(parent) || isSameOrInside(items, parent, id))) {
        return null;
      }
      item.parentId = parent is String ? parent : null;
    case EventType.schedule:
      item.schedule = Schedule.fromJson(data['schedule']);
    case EventType.complete:
      item.completedAt = event.at;
    case EventType.reopen:
      item.completedAt = null;
    case EventType.note:
      final text = data['text'];
      if (text is! String) return null;
      item.note = text;
    case EventType.delete:
      item.deletedAt = event.at;
    case EventType.restore:
      item.deletedAt = null;
    default:
      return null;
  }
  return item..updatedAt = event.at;
}

/// The time record as it is after [event], or null if the event does not apply.
/// [records] is not changed.
///
/// What no longer makes sense when its turn comes, such as pausing a record
/// that another device has finished meanwhile, does not apply.
TimeRecord? applyTimeEvent(Map<String, TimeRecord> records, LogEvent event) {
  final id = event.itemId;
  if (id == null) return null;
  final data = event.data;
  DateTime? time(String key) => parseInstant(data[key]);
  DateTime notBefore(DateTime at, DateTime from) =>
      at.isBefore(from) ? from : at;

  if (event.type == EventType.timeCreate) {
    final start = time('start');
    final end = time('end');
    if (start == null ||
        records.containsKey(id) ||
        (end != null && end.isBefore(start))) {
      return null;
    }
    final tasks = data['tasks'];
    return TimeRecord(id: id, createdAt: event.at, start: start, end: end)
      ..taskIds = tasks is List ? [...tasks.whereType<String>().toSet()] : [];
  }

  final record = records[id]?.copy();
  if (record == null) return null;
  switch (event.type) {
    case EventType.timePause:
      final at = time('at');
      if (at == null || !record.isRunning || record.isPaused) return null;
      record.pauses = _inOrder([
        ...record.pauses,
        Pause(notBefore(at, record.start)),
      ]);
    case EventType.timeResume:
      final at = time('at');
      final open = record.openPause;
      if (at == null || open == null || !record.isRunning) return null;
      record.pauses = [
        for (final pause in record.pauses)
          identical(pause, open)
              ? Pause(open.from, notBefore(at, open.from))
              : pause,
      ];
    case EventType.timeStop:
      final at = time('at');
      if (at == null || !record.isRunning) return null;
      // A record that is finished while paused ends where it was paused.
      record.end = record.openPause?.from ?? notBefore(at, record.start);
      record.pauses = [
        for (final pause in record.pauses)
          if (pause.to != null) pause,
      ];
    case EventType.timeReopen:
      if (record.isRunning) return null;
      record.end = null;
      final pausedFrom = time('pausedFrom');
      if (pausedFrom != null) {
        record.pauses = _inOrder([...record.pauses, Pause(pausedFrom)]);
      }
    case EventType.timeAdjust:
      final start = data.containsKey('start') ? time('start') : record.start;
      final end = data.containsKey('end') ? time('end') : record.end;
      if (start == null ||
          (data.containsKey('end') && end == null) ||
          (end != null && end.isBefore(start))) {
        return null;
      }
      record.start = start;
      record.end = end;
      if (data['pauses'] case final List<Object?> pauses) {
        record.pauses = _inOrder([...pauses.map(Pause.fromJson).nonNulls]);
      }
      // An end closes a pause that was still open.
      if (end != null) {
        record.pauses = [
          for (final pause in record.pauses)
            pause.to == null
                ? Pause(pause.from, notBefore(end, pause.from))
                : pause,
        ];
      }
    case EventType.timeMark:
      final mark = data['mark'];
      final at = time('at');
      if (mark is! String || at == null) return null;
      final label = data['label'];
      record.marks = [
        for (final other in record.marks)
          if (other.id != mark) other,
        Mark(mark, at, label is String ? label : ''),
      ]..sort((a, b) => a.at.compareTo(b.at));
    case EventType.timeUnmark:
      final mark = data['mark'];
      if (!record.marks.any((m) => m.id == mark)) return null;
      record.marks = [
        for (final other in record.marks)
          if (other.id != mark) other,
      ];
    case EventType.timeLink:
      final task = data['task'];
      if (task is! String || record.taskIds.contains(task)) return null;
      record.taskIds = [...record.taskIds, task];
    case EventType.timeUnlink:
      final task = data['task'];
      if (!record.taskIds.contains(task)) return null;
      record.taskIds = [
        for (final other in record.taskIds)
          if (other != task) other,
      ];
    case EventType.timeNote:
      final text = data['text'];
      if (text is! String) return null;
      record.note = text;
    case EventType.timeDelete:
      record.deletedAt = event.at;
    case EventType.timeRestore:
      record.deletedAt = null;
    default:
      return null;
  }
  return record..updatedAt = event.at;
}

List<Pause> _inOrder(List<Pause> pauses) =>
    pauses..sort((a, b) => a.from.compareTo(b.from));

/// The order in which every device applies operations: by time, and by id when
/// the times are equal, so that a tie is settled the same way everywhere.
int compareEvents(LogEvent a, LogEvent b) {
  final byTime = a.at.compareTo(b.at);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

/// The items after applying all of [events] from nothing, in the order of
/// [compareEvents]. An event that does not apply when its turn comes, such as a
/// move that would now make a folder contain itself because of a move made on
/// another device, is skipped, and it is skipped the same way on every device.
Map<String, Item> replay(Iterable<LogEvent> events) {
  final items = <String, Item>{};
  for (final event in events.toList()..sort(compareEvents)) {
    final next = applyEvent(items, event);
    if (next != null) items[next.id] = next;
  }
  return items;
}

/// The time records after applying all of [events], as [replay] does for items.
Map<String, TimeRecord> replayRecords(Iterable<LogEvent> events) {
  final records = <String, TimeRecord>{};
  for (final event in events.toList()..sort(compareEvents)) {
    final next = applyTimeEvent(records, event);
    if (next != null) records[next.id] = next;
  }
  return records;
}

/// Whether [folderId] is [id] itself or lies inside it.
bool isSameOrInside(Map<String, Item> items, String? folderId, String id) {
  for (var node = items[folderId]; node != null; node = items[node.parentId]) {
    if (node.id == id) return true;
  }
  return false;
}
