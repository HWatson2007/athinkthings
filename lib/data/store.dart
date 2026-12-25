import 'package:flutter/foundation.dart';

import '../core/civil_date.dart';
import '../core/timezone.dart';
import 'apply.dart' as rules;
import 'event.dart';
import 'item.dart';
import 'storage.dart';
import 'time_record.dart';

part 'time_store.dart';

enum ThemeSetting { system, light, dark }

/// One entry of a day's schedule. [minutes] is null for all-day entries.
typedef AgendaEntry = ({Item item, int? minutes});

/// One revision of a note.
typedef NoteVersion = ({int number, String text, LogEvent event});

/// App state. Every change is saved before memory is updated.
class Store extends ChangeNotifier {
  Store({
    required this._storage,
    required this.zones,
    required this.systemZoneName,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final snapshot = _storage.load();
    snapshot.items.forEach(_put);
    for (final record in snapshot.records) {
      _records[record.id] = record;
    }
    _lastEventAt = snapshot.lastEventAt;
    _zoneSetting = snapshot.settings[SettingKey.timezone];
    _theme =
        ThemeSetting.values.asNameMap()[snapshot.settings[SettingKey.theme]] ??
        ThemeSetting.system;
    _showDone = snapshot.settings[SettingKey.hideDone] != 'true';
  }

  final Storage _storage;
  final ZoneDatabase zones;

  /// The zone the operating system is set to; see [followSystemZone].
  String systemZoneName;
  final DateTime Function() _clock;

  final _items = <String, Item>{};

  /// The items directly in each folder (null is the root), deleted ones included.
  final _children = <String?, List<Item>>{};

  /// The time records, deleted ones included.
  final _records = <String, TimeRecord>{};

  /// The history read last, so that rebuilding a screen does not query again.
  ({String id, List<LogEvent> events})? _recent;

  /// When the latest operation known here happened, whichever device made it.
  DateTime? _lastEventAt;
  String? _zoneSetting;
  ThemeSetting _theme = ThemeSetting.system;
  bool _showDone = true;
  String? _error;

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

  /// Whether the Directory lists completed tasks.
  bool get showDone => _showDone;

  /// Notes that the operating system now uses the zone [name], as when a phone
  /// travels. It only matters while no zone has been chosen by hand.
  void followSystemZone(String name) {
    if (name == systemZoneName) return;
    systemZoneName = name;
    notifyListeners();
  }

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

  /// Contents of a folder (null is the root): folders first, then unfinished
  /// tasks, then done ones, each group by creation.
  List<Item> children(String? parentId) =>
      (_children[parentId] ?? const <Item>[])
          .where((i) => i.deletedAt == null)
          .toList()
        ..sort((a, b) {
          if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
          if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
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

  /// A day's entries: all-day first, the done ones of those last, then timed
  /// ones in order of time, done or not.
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
      if (byTime != 0) return byTime;
      if (a.minutes == null && a.item.isDone != b.item.isDone) {
        return a.item.isDone ? 1 : -1;
      }
      return a.item.order.compareTo(b.item.order);
    });
  }

  /// Dates that have something scheduled.
  Set<CivilDate> get scheduledDates => {
    for (final item in visibleItems)
      if (!item.isFolder && item.schedule != null)
        localize(item.schedule!).date,
  };

  /// Every operation on an item or time record, oldest first. Read from storage
  /// when asked for.
  List<LogEvent> historyOf(String id) {
    if (_recent?.id != id) {
      _recent = (id: id, events: List.unmodifiable(_storage.historyOf(id)));
    }
    return _recent!.events;
  }

  List<NoteVersion> noteVersions(String id) {
    var number = 0;
    return [
      for (final event in historyOf(id))
        if (EventType.isNote(event.type))
          (
            number: ++number,
            text: event.data['text'] as String? ?? '',
            event: event,
          ),
    ];
  }

  /// Whether [folderId] is [id] itself or lies inside it.
  bool isSameOrInside(String? folderId, String id) =>
      rules.isSameOrInside(_items, folderId, id);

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
    final written = _commit(EventType.create, id, {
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
    return _commit(EventType.rename, id, {'title': name, 'from': item.title});
  }

  bool move(String id, String? parentId) {
    final item = _items[id];
    if (item == null) return false;
    if (parentId != null && _items[parentId]?.isFolder != true) return false;
    if (isSameOrInside(parentId, id)) return false;
    if (item.parentId == parentId) return true;
    return _commit(EventType.move, id, {
      'parent': parentId,
      'from': item.parentId,
    });
  }

  bool setSchedule(String id, Schedule? schedule) {
    final item = _items[id];
    if (item == null || item.isFolder) return false;
    if (item.schedule == schedule) return true;
    return _commit(EventType.schedule, id, {
      'schedule': schedule?.toJson(),
      'from': item.schedule?.toJson(),
    });
  }

  bool setDone(String id, bool done) {
    final item = _items[id];
    if (item == null || item.isFolder) return false;
    if (item.isDone == done) return true;
    return _commit(done ? EventType.complete : EventType.reopen, id);
  }

  /// Saves a new note revision. [restoredFrom] is the revision it was restored from.
  bool setNote(String id, String text, {int? restoredFrom}) {
    final item = _items[id];
    if (item == null) return false;
    if (item.note == text) return true;
    return _commit(EventType.note, id, {
      'text': text,
      'restoredFrom': ?restoredFrom,
    });
  }

  /// Soft delete: history is kept and the item can be restored.
  bool delete(String id) {
    final item = _items[id];
    if (item == null) return false;
    if (item.deletedAt != null) return true;
    return _commit(EventType.delete, id);
  }

  bool restore(String id) {
    final item = _items[id];
    if (item == null || item.deletedAt == null) return false;
    // If a parent is still deleted, restore to the root; otherwise it would stay hidden.
    final parent = _items[item.parentId];
    if (parent != null && !isVisible(parent) && !move(id, null)) return false;
    return _commit(EventType.restore, id);
  }

  bool setZoneSetting(String? name) {
    if (name != null && zones.find(name) == null) return false;
    if (_zoneSetting == name) return true;
    if (!_write(() => _storage.saveSetting(SettingKey.timezone, name))) {
      return false;
    }
    _zoneSetting = name;
    notifyListeners();
    return true;
  }

  bool setTheme(ThemeSetting theme) {
    if (_theme == theme) return true;
    if (!_write(() => _storage.saveSetting(SettingKey.theme, theme.name))) {
      return false;
    }
    _theme = theme;
    notifyListeners();
    return true;
  }

  bool setShowDone(bool show) {
    if (_showDone == show) return true;
    final value = show ? null : 'true';
    if (!_write(() => _storage.saveSetting(SettingKey.hideDone, value))) {
      return false;
    }
    _showDone = show;
    notifyListeners();
    return true;
  }

  /// Takes in operations held by the sync server and applies them. Returns how
  /// many were new, or null when the write failed, as [error] then says.
  int? merge(Iterable<LogEvent> events) {
    var added = 0;
    Snapshot? snapshot;
    final written = _write(() {
      added = _storage.merge(events);
      if (added > 0) snapshot = _storage.load();
    });
    if (!written) return null;
    if (snapshot == null) return 0;
    // The order of items can change, so they are rebuilt, not updated in place.
    _items.clear();
    _children.clear();
    snapshot!.items.forEach(_put);
    _records
      ..clear()
      ..addEntries([
        for (final record in snapshot!.records) MapEntry(record.id, record),
      ]);
    _lastEventAt = snapshot!.lastEventAt;
    _recent = null;
    notifyListeners();
    return added;
  }

  // ───────────────────────── Internals

  bool _commit(
    String type,
    String itemId, [
    Map<String, Object?> data = const {},
  ]) {
    final event = _event(type, itemId, data);
    final next = rules.applyEvent(_items, event);
    if (next == null || !_write(() => _storage.save(event, next))) return false;
    _put(next);
    _committed(event);
    return true;
  }

  /// An operation made now.
  LogEvent _event(String type, String id, Map<String, Object?> data) {
    // Later than every operation known here, even when this clock is behind
    // that of the device which made it: an operation made after seeing another
    // must be applied after it, and an equal time would leave that to chance.
    var at = now;
    final last = _lastEventAt;
    if (last != null && !at.isAfter(last)) {
      at = last.add(const Duration(microseconds: 1));
    }
    return LogEvent(
      id: LogEvent.newId(),
      at: at,
      zone: zone.name,
      type: type,
      itemId: id,
      data: data,
    );
  }

  /// Notes that [event] has been saved and applied.
  void _committed(LogEvent event) {
    _lastEventAt = event.at;
    if (_recent?.id == event.itemId) _recent = null;
    notifyListeners();
  }

  /// Runs a write; on failure reports it and returns false.
  bool _write(void Function() write) {
    try {
      write();
    } on Exception catch (error) {
      _error = 'Could not save. This change was not applied: $error';
      notifyListeners();
      return false;
    }
    _error = null;
    return true;
  }

  /// Adds an item, or updates the one with the same id in place.
  void _put(Item next) {
    final item = _items[next.id];
    if (item == null) {
      _items[next.id] = next;
      (_children[next.parentId] ??= []).add(next);
      return;
    }
    if (item.parentId != next.parentId) {
      _children[item.parentId]!.remove(item);
      (_children[next.parentId] ??= []).add(item);
    }
    item.takeStateOf(next);
  }
}
