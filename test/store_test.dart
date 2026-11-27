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
  void append(LogEvent event) => throw const FileSystemException('disk full');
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

  test('records when each operation happened and reloads the same state', () {
    var store = open();
    final folder = store.create(ItemKind.folder, 'Work')!;
    final task = store.create(
      ItemKind.task,
      'Weekly report',
      parentId: folder.id,
    )!;
    now = DateTime.utc(2026, 11, 27, 2);
    store.setDone(task.id, true);
    now = DateTime.utc(2026, 11, 27, 3);
    store.setNote(task.id, 'first');
    now = DateTime.utc(2026, 11, 27, 4);
    store.setNote(task.id, 'second');

    store = reopen();
    final loaded = store.item(task.id)!;
    expect(loaded.createdAt, DateTime.utc(2026, 11, 27, 1));
    expect(loaded.completedAt, DateTime.utc(2026, 11, 27, 2));
    expect(loaded.updatedAt, DateTime.utc(2026, 11, 27, 4));
    expect(loaded.note, 'second');
    expect(loaded.parentId, folder.id);
    expect(
      [for (final v in store.noteVersions(task.id)) (v.number, v.text)],
      [(1, 'first'), (2, 'second')],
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

  test('nothing is logged when nothing changes', () {
    final store = open();
    final task = store.create(ItemKind.task, 'Alpha')!;
    store.rename(task.id, '  Alpha ');
    store.setDone(task.id, false);
    store.setNote(task.id, '');
    store.move(task.id, null);
    store.setSchedule(task.id, null);
    expect(store.historyOf(task.id), hasLength(1));
    expect(store.create(ItemKind.task, '   '), isNull);
  });

  test('timed entries follow the time zone, all-day entries do not', () {
    var store = open();
    final date = CivilDate(2026, 11, 27);
    final timed = store.create(
      ItemKind.task,
      'Timed',
      schedule: store.scheduleFor(date, 9 * 60),
    )!;
    final allDay = store.create(
      ItemKind.task,
      'All day',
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

  test('a folder cannot be moved into itself', () {
    final store = open();
    final a = store.create(ItemKind.folder, 'a')!;
    final b = store.create(ItemKind.folder, 'b', parentId: a.id)!;
    expect(store.move(a.id, b.id), isFalse);
    expect(store.move(a.id, a.id), isFalse);
    expect(store.pathLabel(b.id), 'a / b');
  });

  test('deleting a folder hides its contents until restored', () {
    var store = open();
    final date = CivilDate(2026, 11, 27);
    final folder = store.create(ItemKind.folder, 'Box')!;
    final task = store.create(
      ItemKind.task,
      'Errand',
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

  test('restoring under a deleted parent moves to the root', () {
    final store = open();
    final folder = store.create(ItemKind.folder, 'Box')!;
    final task = store.create(ItemKind.task, 'Errand', parentId: folder.id)!;
    store.delete(task.id);
    store.delete(folder.id);
    store.restore(task.id);
    expect(store.item(task.id)!.parentId, isNull);
    expect(store.isVisible(store.item(task.id)!), isTrue);
  });

  test('the journal only appends; a torn last line is harmless', () {
    var store = open();
    store.create(ItemKind.task, 'complete');
    journal.close();
    final file = File('${dir.path}/journal.jsonl');
    file.writeAsStringSync('{"v":1,"id":"x","at', mode: FileMode.append);
    final before = file.readAsStringSync();

    store = open();
    expect(journal.damagedLines, 1);
    store.create(ItemKind.task, 'later');
    expect(file.readAsStringSync(), startsWith(before));

    store = reopen();
    expect(store.children(null).map((i) => i.title), ['complete', 'later']);
  });

  test('the same data cannot be opened twice', () {
    open();
    expect(
      () => Journal.open('${dir.path}/journal.jsonl'),
      throwsA(isA<JournalLocked>()),
    );
  });

  test('a failed write leaves state unchanged and reports it', () {
    open();
    final store = Store(
      sink: _FailingSink(),
      zones: zones,
      systemZoneName: 'UTC',
    );
    expect(store.create(ItemKind.task, 'Alpha'), isNull);
    expect(store.children(null), isEmpty);
    expect(store.error, contains('disk full'));
  });
}
