import 'dart:io';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/core/timezone.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/journal.dart';
import 'package:athinkthings/data/store.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingSink implements EventSink {
  @override
  void append(LogEvent event) => throw const FileSystemException('磁盘已满');
}

void main() {
  late Directory dir;
  late Journal journal;
  late DateTime now;
  final zones = ZoneDatabase();

  Store open() {
    journal = Journal.open('${dir.path}/journal.jsonl');
    return Store(
      sink: journal,
      history: journal.events,
      zones: zones,
      systemZoneName: 'Asia/Shanghai',
      clock: () => now,
    );
  }

  Store reopen() {
    journal.close();
    return open();
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('att_store');
    now = DateTime.utc(2026, 11, 27, 1);
  });

  tearDown(() {
    journal.close();
    dir.deleteSync(recursive: true);
  });

  test('记录每次操作的时间，重启后状态一致', () {
    var store = open();
    final folder = store.create(ItemKind.folder, '工作')!;
    final task = store.create(ItemKind.task, '周报', parentId: folder.id)!;
    now = DateTime.utc(2026, 11, 27, 2);
    store.setDone(task.id, true);
    now = DateTime.utc(2026, 11, 27, 3);
    store.setNote(task.id, '第一版');
    now = DateTime.utc(2026, 11, 27, 4);
    store.setNote(task.id, '第二版');

    store = reopen();
    final loaded = store.item(task.id)!;
    expect(loaded.createdAt, DateTime.utc(2026, 11, 27, 1));
    expect(loaded.completedAt, DateTime.utc(2026, 11, 27, 2));
    expect(loaded.updatedAt, DateTime.utc(2026, 11, 27, 4));
    expect(loaded.note, '第二版');
    expect(loaded.parentId, folder.id);
    expect(
      [for (final v in store.noteVersions(task.id)) (v.number, v.text)],
      [(1, '第一版'), (2, '第二版')],
    );
    expect(store.noteVersions(task.id).first.event.at.hour, 3);
    expect(store.historyOf(task.id).map((e) => e.type), [
      EventType.create,
      EventType.complete,
      EventType.note,
      EventType.note,
    ]);
    expect(store.historyOf(task.id).first.zone, 'Asia/Shanghai');
  });

  test('没有实际变化时不写日志', () {
    final store = open();
    final task = store.create(ItemKind.task, '甲')!;
    store.rename(task.id, '  甲 ');
    store.setDone(task.id, false);
    store.setNote(task.id, '');
    store.move(task.id, null);
    store.setSchedule(task.id, null);
    expect(store.historyOf(task.id), hasLength(1));
    expect(store.create(ItemKind.task, '   '), isNull);
  });

  test('定时安排随时区换算，全天安排不移动', () {
    var store = open();
    final date = CivilDate(2026, 11, 27);
    final timed = store.create(
      ItemKind.task,
      '定时',
      schedule: store.scheduleFor(date, 9 * 60),
    )!;
    final allDay = store.create(
      ItemKind.task,
      '全天',
      schedule: store.scheduleFor(date, null),
    )!;
    expect(store.agenda(date).map((e) => e.item.id), [allDay.id, timed.id]);

    expect(store.setZoneSetting('America/New_York'), isTrue);
    expect(store.agenda(date).single.item.id, allDay.id);
    final previous = store.agenda(date.addDays(-1)).single;
    expect(previous.item.id, timed.id);
    expect(previous.minutes, 20 * 60);

    store = reopen();
    expect(store.zone.name, 'America/New_York');
    expect(store.setZoneSetting('Mars/Olympus'), isFalse);
    store.setZoneSetting(null);
    expect(store.zone.name, 'Asia/Shanghai');
  });

  test('移动文件夹不能形成环', () {
    final store = open();
    final a = store.create(ItemKind.folder, 'a')!;
    final b = store.create(ItemKind.folder, 'b', parentId: a.id)!;
    expect(store.move(a.id, b.id), isFalse);
    expect(store.move(a.id, a.id), isFalse);
    expect(store.pathLabel(b.id), 'a / b');
  });

  test('删除文件夹隐藏其内容，恢复后重新出现', () {
    var store = open();
    final date = CivilDate(2026, 11, 27);
    final folder = store.create(ItemKind.folder, '夹')!;
    final task = store.create(
      ItemKind.task,
      '事',
      parentId: folder.id,
      schedule: AllDay(date),
    )!;
    store.delete(folder.id);
    expect(store.agenda(date), isEmpty);
    expect(store.deletedItems.single.id, folder.id);

    store = reopen();
    expect(store.agenda(date), isEmpty);
    store.restore(folder.id);
    expect(store.agenda(date).single.item.id, task.id);
  });

  test('上级仍被删除时恢复到根目录', () {
    final store = open();
    final folder = store.create(ItemKind.folder, '夹')!;
    final task = store.create(ItemKind.task, '事', parentId: folder.id)!;
    store.delete(task.id);
    store.delete(folder.id);
    store.restore(task.id);
    expect(store.item(task.id)!.parentId, isNull);
    expect(store.isVisible(store.item(task.id)!), isTrue);
  });

  test('日志只追加；残缺的末行不影响后续写入', () {
    var store = open();
    store.create(ItemKind.task, '完整');
    journal.close();
    final file = File('${dir.path}/journal.jsonl');
    file.writeAsStringSync('{"v":1,"id":"x","at', mode: FileMode.append);
    final before = file.readAsStringSync();

    store = open();
    expect(journal.damagedLines, 1);
    store.create(ItemKind.task, '之后');
    expect(file.readAsStringSync(), startsWith(before));

    store = reopen();
    expect(store.children(null).map((i) => i.title), ['完整', '之后']);
  });

  test('同一份数据不能被打开两次', () {
    open();
    expect(
      () => Journal.open('${dir.path}/journal.jsonl'),
      throwsA(isA<JournalLocked>()),
    );
  });

  test('写入失败时状态保持不变并给出提示', () {
    open();
    final store = Store(
      sink: _FailingSink(),
      zones: zones,
      systemZoneName: 'UTC',
    );
    expect(store.create(ItemKind.task, '甲'), isNull);
    expect(store.children(null), isEmpty);
    expect(store.error, contains('磁盘已满'));
  });
}
