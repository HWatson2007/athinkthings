import 'package:flutter/foundation.dart';

import '../core/civil_date.dart';
import '../core/timezone.dart';
import 'event.dart';
import 'item.dart';
import 'journal.dart';

enum ThemeSetting { system, light, dark }

/// 日程视图里的一条安排。[minutes] 为 null 表示全天。
typedef AgendaEntry = ({Item item, int? minutes});

/// 备注的一个历史版本。
typedef NoteVersion = ({int number, String text, LogEvent event});

/// 应用状态。所有修改都先写入日志，成功后才改内存中的状态。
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

  /// 最近一次写入失败的说明。
  String? get error => _error;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ───────────────────────── 设置与时间

  /// 用户手动指定的时区；null 表示跟随系统。
  String? get zoneSetting => _zoneSetting;

  ThemeSetting get theme => _theme;

  Zone get zone =>
      (_zoneSetting == null ? null : zones.find(_zoneSetting!)) ??
      zones.find(systemZoneName) ??
      Zone.fixed('UTC');

  DateTime get now => _clock().toUtc();

  CivilDate get today => CivilDate.of(zone.toWall(now));

  /// 某条安排在当前时区下落在哪一天、几点。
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

  /// 把当前时区下的日期和时间组合成安排。
  Schedule scheduleFor(CivilDate date, int? minutes) => minutes == null
      ? AllDay(date)
      : Timed(zone.instantOf(date, minutes), zone.name);

  // ───────────────────────── 查询

  Item? item(String? id) => id == null ? null : _items[id];

  /// 自身和所有上级都没有被删除。
  bool isVisible(Item item) {
    for (Item? node = item; node != null; node = _items[node.parentId]) {
      if (node.deletedAt != null) return false;
    }
    return true;
  }

  /// 某个文件夹（null 为根）下的内容：文件夹在前，其余按创建顺序。
  List<Item> children(String? parentId) =>
      _items.values
          .where((i) => i.parentId == parentId && i.deletedAt == null)
          .toList()
        ..sort((a, b) {
          if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
          return a.order.compareTo(b.order);
        });

  /// 从根到直接上级的文件夹链。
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
    if (folder == null) return '根目录';
    return [...ancestors(folder), folder].map((f) => f.title).join(' / ');
  }

  Iterable<Item> get visibleItems => _items.values.where(isVisible);

  /// 被直接删除的项目，最近删除的在前。
  List<Item> get deletedItems =>
      _items.values.where((i) => i.deletedAt != null).toList()
        ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));

  /// 某一天的安排：全天在前，定时的按时间排序。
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

  /// 有安排的日期。
  Set<CivilDate> get scheduledDates => {
    for (final item in visibleItems)
      if (!item.isFolder && item.schedule != null)
        localize(item.schedule!).date,
  };

  /// 一个项目的全部操作记录，按发生顺序。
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

  /// [folderId] 是否为 [id] 本身或它的下级。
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

  // ───────────────────────── 操作
  // 没有实际变化时不写日志；返回 false 表示写入失败或参数无效。

  /// 返回新项目；标题为空或写入失败时返回 null。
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

  /// 保存一个新的备注版本。[restoredFrom] 记录它恢复自第几版。
  bool setNote(String id, String text, {int? restoredFrom}) {
    final item = _items[id];
    if (item == null) return false;
    if (item.note == text) return true;
    return _record(EventType.note, id, {
      'text': text,
      'restoredFrom': ?restoredFrom,
    });
  }

  /// 软删除：历史保留，可以恢复。
  bool delete(String id) {
    final item = _items[id];
    if (item == null) return false;
    if (item.deletedAt != null) return true;
    return _record(EventType.delete, id);
  }

  bool restore(String id) {
    final item = _items[id];
    if (item == null || item.deletedAt == null) return false;
    // 上级仍处于删除状态时，恢复到根目录，否则恢复后依然看不到。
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

  // ───────────────────────── 内部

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
      _error = '保存失败，这次修改没有生效：$error';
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
        return; // 更新版本写入的未知事件：忽略。
    }
    item.updatedAt = event.at;
    _history[id]!.add(event);
  }
}
