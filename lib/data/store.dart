import 'package:flutter/foundation.dart';

import '../core/civil_date.dart';
import '../core/timezone.dart';
import 'event.dart';
import 'item.dart';
import 'journal.dart';

enum ThemeSetting { system, light, dark }

/// One entry of a day's schedule. [minutes] is null for all-day entries.
typedef AgendaEntry = ({Item item, int? minutes});

/// One revision of a note.
typedef NoteVersion = ({int number, String text, LogEvent event});

/// App state. Every change is written to the journal before memory is updated.
class Store extends ChangeNotifier {
  Store({
    required this._sink,
    required this.zones,
    required this.systemZoneName,
    Iterable<LogEvent> history = const [],
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    history.forEach(_apply);
  }

  final EventSink _sink;
  final ZoneDatabase zones;
  final String systemZoneName;
  final DateTime Function() _clock;

  final _items = <String, Item>{};
  final _history = <String, List<LogEvent>>{};
  String? _zoneSetting;
  ThemeSetting _theme = ThemeSetting.system;
  String? _error;
  int _created = 0;

  /// Describes the most recent failed write.
  String? get error => _error;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ───────────────────────── Settings and time

  /// The zone chosen by the user; null follows the system.
  String? get zoneSetting => _zoneSetting;

  ThemeSetting get theme => _theme;

  Zone get zone =>
      (_zoneSetting == null ? null : zones.find(_zoneSetting!)) ??
      zones.find(systemZoneName) ??
      Zone.fixed('UTC');

  DateTime get now => _clock().toUtc();

  CivilDate get today => CivilDate.of(zone.toWall(now));

  /// The day and time a schedule falls on in the current zone.
  ({CivilDate date, int? minutes}) localize(Schedule schedule) {
    switch (schedule) {
      case AllDay(:final date):
        return (date: date, minutes: null);
      case Timed(:final instant):
        final wall = zone.toWall(instant);
        return (
          date: CivilDate.of(wall),
          minutes: wall.hour * 60 + wall.minute,
        );
    }
  }

  /// Builds a schedule from a date and time in the current zone.
  Schedule scheduleFor(CivilDate date, int? minutes) => minutes == null
      ? AllDay(date)
      : Timed(zone.instantOf(date, minutes), zone.name);

  // ───────────────────────── Queries

  Item? item(String? id) => id == null ? null : _items[id];

  /// Neither the item nor any ancestor is deleted.
  bool isVisible(Item item) {
    for (Item? node = item; node != null; node = _items[node.parentId]) {
      if (node.deletedAt != null) return false;
    }
    return true;
  }

  /// Contents of a folder (null is the root): folders first, then by creation.
  List<Item> children(String? parentId) =>
      _items.values
          .where((i) => i.parentId == parentId && i.deletedAt == null)
          .toList()
        ..sort((a, b) {
          if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
          return a.order.compareTo(b.order);
        });

  /// Folders from the root down to the immediate parent.
  List<Item> ancestors(Item item) {
    final chain = <Item>[];
    var node = _items[item.parentId];
    while (node != null) {
      chain.add(node);
      node = _items[node.parentId];
    }
    return chain.reversed.toList();
  }

  String pathLabel(String? folderId) {
    final folder = _items[folderId];
    if (folder == null) return 'Root';
    return [...ancestors(folder), folder].map((f) => f.title).join(' / ');
  }

  Iterable<Item> get visibleItems => _items.values.where(isVisible);

  /// Items deleted directly, most recent first.
  List<Item> get deletedItems =>
      _items.values.where((i) => i.deletedAt != null).toList()
        ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));

  /// A day's entries: all-day first, then timed ones in order.
  List<AgendaEntry> agenda(CivilDate date) {
    final entries = <AgendaEntry>[];
    for (final item in visibleItems) {
      final schedule = item.schedule;
      if (item.isFolder || schedule == null) continue;
      final local = localize(schedule);
      if (local.date == date) {
        entries.add((item: item, minutes: local.minutes));
      }
    }
    return entries..sort((a, b) {
      final byTime = (a.minutes ?? -1).compareTo(b.minutes ?? -1);
      return byTime != 0 ? byTime : a.item.order.compareTo(b.item.order);
    });
  }

  /// Dates that have something scheduled.
  Set<CivilDate> get scheduledDates => {
    for (final item in visibleItems)
      if (!item.isFolder && item.schedule != null)
        localize(item.schedule!).date,
  };

  /// Every operation on an item, oldest first.
  List<LogEvent> historyOf(String id) => List.unmodifiable(_history[id] ?? []);

  List<NoteVersion> noteVersions(String id) {
    var number = 0;
    return [
      for (final event in _history[id] ?? const <LogEvent>[])
        if (event.type == EventType.note)
          (
            number: ++number,
            text: event.data['text'] as String? ?? '',
            event: event,
          ),
    ];
  }

  /// Whether [folderId] is [id] itself or lies inside it.
  bool isSameOrInside(String? folderId, String id) {
    for (
      var node = _items[folderId];
      node != null;
      node = _items[node.parentId]
    ) {
      if (node.id == id) return true;
    }
    return false;
  }

  // ───────────────────────── Operations
  // Nothing is logged when nothing changes; false means a failed write or bad input.

  /// Returns the new item, or null for an empty title or a failed write.
  Item? create(
    ItemKind kind,
    String title, {
    String? parentId,
    Schedule? schedule,
  }) {
    final name = title.trim();
    if (name.isEmpty) return null;
    if (parentId != null && _items[parentId]?.isFolder != true) return null;
    final id = LogEvent.newId();
    final written = _record(EventType.create, id, {
      'kind': kind.name,
      'title': name,
      'parent': ?parentId,
      'schedule': ?schedule?.toJson(),
    });
    return written ? _items[id] : null;
  }

  bool rename(String id, String title) {
    final item = _items[id];
    final name = title.trim();
    if (item == null || name.isEmpty) return false;
    if (item.title == name) return true;
    return _record(EventType.rename, id, {'title': name, 'from': item.title});
  }

  bool move(String id, String? parentId) {
    final item = _items[id];
    if (item == null) return false;
    if (parentId != null && _items[parentId]?.isFolder != true) return false;
    if (isSameOrInside(parentId, id)) return false;
    if (item.parentId == parentId) return true;
    return _record(EventType.move, id, {
      'parent': parentId,
      'from': item.parentId,
    });
  }

  bool setSchedule(String id, Schedule? schedule) {
    final item = _items[id];
    if (item == null || item.isFolder) return false;
    if (item.schedule == schedule) return true;
    return _record(EventType.schedule, id, {
      'schedule': schedule?.toJson(),
      'from': item.schedule?.toJson(),
    });
  }

  bool setDone(String id, bool done) {
    final item = _items[id];
    if (item == null || item.isFolder) return false;
    if (item.isDone == done) return true;
    return _record(done ? EventType.complete : EventType.reopen, id);
  }

  /// Saves a new note revision. [restoredFrom] is the revision it was restored from.
  bool setNote(String id, String text, {int? restoredFrom}) {
    final item = _items[id];
    if (item == null) return false;
    if (item.note == text) return true;
    return _record(EventType.note, id, {
      'text': text,
      'restoredFrom': ?restoredFrom,
    });
  }

  /// Soft delete: history is kept and the item can be restored.
  bool delete(String id) {
    final item = _items[id];
    if (item == null) return false;
    if (item.deletedAt != null) return true;
    return _record(EventType.delete, id);
  }

  bool restore(String id) {
    final item = _items[id];
    if (item == null || item.deletedAt == null) return false;
    // If a parent is still deleted, restore to the root; otherwise it would stay hidden.
    final parent = _items[item.parentId];
    if (parent != null && !isVisible(parent) && !move(id, null)) return false;
    return _record(EventType.restore, id);
  }

  bool setZoneSetting(String? name) {
    if (name != null && zones.find(name) == null) return false;
    if (_zoneSetting == name) return true;
    return _record(EventType.setting, null, {
      'key': 'timezone',
      'value': name,
      'from': _zoneSetting,
    });
  }

  bool setTheme(ThemeSetting theme) {
    if (_theme == theme) return true;
    return _record(EventType.setting, null, {
      'key': 'theme',
      'value': theme.name,
      'from': _theme.name,
    });
  }

  // ───────────────────────── Internals

  bool _record(
    String type,
    String? itemId, [
    Map<String, Object?> data = const {},
  ]) {
    final event = LogEvent(
      id: LogEvent.newId(),
      at: now,
      zone: zone.name,
      type: type,
      itemId: itemId,
      data: data,
    );
    try {
      _sink.append(event);
    } on Exception catch (error) {
      _error = 'Could not save. This change was not applied: $error';
      notifyListeners();
      return false;
    }
    _error = null;
    _apply(event);
    notifyListeners();
    return true;
  }

  void _apply(LogEvent event) {
    final data = event.data;
    if (event.type == EventType.setting) {
      final value = data['value'];
      switch (data['key']) {
        case 'timezone':
          _zoneSetting = value is String ? value : null;
        case 'theme':
          _theme = ThemeSetting.values.asNameMap()[value] ?? _theme;
      }
      return;
    }

    final id = event.itemId;
    if (id == null) return;

    if (event.type == EventType.create) {
      final kind = ItemKind.values.asNameMap()[data['kind']];
      final title = data['title'];
      final parent = data['parent'];
      if (kind == null || title is! String || _items.containsKey(id)) return;
      _items[id] = Item(
        id: id,
        kind: kind,
        title: title,
        createdAt: event.at,
        order: _created++,
        parentId: parent is String && _items.containsKey(parent)
            ? parent
            : null,
        schedule: Schedule.fromJson(data['schedule']),
      );
      _history[id] = [event];
      return;
    }

    final item = _items[id];
    if (item == null) return;
    switch (event.type) {
      case EventType.rename:
        final title = data['title'];
        if (title is! String) return;
        item.title = title;
      case EventType.move:
        final parent = data['parent'];
        if (parent is String &&
            (!_items.containsKey(parent) || isSameOrInside(parent, id))) {
          return;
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
        if (text is! String) return;
        item.note = text;
      case EventType.delete:
        item.deletedAt = event.at;
      case EventType.restore:
        item.deletedAt = null;
      default:
        return; // An event type from a newer version: ignore it.
    }
    item.updatedAt = event.at;
    _history[id]!.add(event);
  }
}
