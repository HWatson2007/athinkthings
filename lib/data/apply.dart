/// The rules that turn an operation into a change to an item.
library;

import 'event.dart';
import 'item.dart';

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

/// Whether [folderId] is [id] itself or lies inside it.
bool isSameOrInside(Map<String, Item> items, String? folderId, String id) {
  for (var node = items[folderId]; node != null; node = items[node.parentId]) {
    if (node.id == id) return true;
  }
  return false;
}
