// Time records: the timer, corrections by hand, and merging them across devices.
import 'dart:io';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/sqlite_storage.dart';
import 'package:athinkthings/data/store.dart';
import 'package:athinkthings/data/time_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support.dart';

/// Everything about a record that devices must agree on.
String fields(TimeRecord r) => [
  r.id,
  r.start,
  r.end,
  [for (final p in r.pauses) p.toJson()],
  [for (final m in r.marks) m.toJson()],
  r.taskIds,
  r.note,
  r.deletedAt,
  r.updatedAt,
].join('|');

/// The records as the database holds them, which must be what the app holds.
String describeRecords(Device device) {
  final rows = device.storage.load().records
    ..sort((a, b) => a.id.compareTo(b.id));
  for (final row in rows) {
    expect(fields(device.store.record(row.id)!), fields(row));
  }
  return rows.map(fields).join('\n');
}

void exchange(Device a, Device b) {
  final fromA = List.of(a.made);
  final fromB = List.of(b.made);
  a.store.merge(fromB);
  b.store.merge(fromA);
}

void main() {
  late Device a;
  late Store store;
  final day = CivilDate(2026, 11, 27);

  setUp(() {
    // 01:00 UTC is 09:00 in Shanghai.
    a = Device(DateTime.utc(2026, 11, 27, 1));
    store = a.store;
  });

  TimeRecord now(TimeRecord record) => store.record(record.id)!;
  Duration active(TimeRecord record) => now(record).active(store.now);

  test('the time of a pause is not counted', () {
    final record = store.startTimer()!;
    a.at(1, 30);
    store.pauseTimer(record.id);
    a.at(1, 45);
    expect(active(record), const Duration(minutes: 30));
    expect(now(record).isPaused, isTrue);
    store.resumeTimer(record.id);
    a.at(2);
    store.finishTimer(record.id);
    a.at(5);

    expect(now(record).isRunning, isFalse);
    expect(active(record), const Duration(minutes: 45));
    expect(now(record).paused(store.now), const Duration(minutes: 15));
    expect(store.activeRecord, isNull);
  });

  test(
    'finishing while paused ends where it was paused, and can be undone',
    () {
      final record = store.startTimer()!;
      a.at(1, 20);
      store.pauseTimer(record.id);
      a.at(3);
      store.finishTimer(record.id);

      expect(now(record).end, DateTime.utc(2026, 11, 27, 1, 20));
      expect(now(record).pauses, isEmpty);
      expect(active(record), const Duration(minutes: 20));

      store.reopenTimer(
        record.id,
        pausedFrom: DateTime.utc(2026, 11, 27, 1, 20),
      );
      expect(now(record).isPaused, isTrue);
      expect(active(record), const Duration(minutes: 20));
    },
  );

  test('flags, tasks and notes are kept, each with its history', () {
    final task = store.create(ItemKind.task, 'Report')!;
    final record = store.startTimer()!;
    a.at(1, 10);
    final mark = store.markMoment(record.id)!;
    store.editMark(record.id, mark, label: 'call');
    store.linkTask(record.id, task.id);
    store.setRecordNote(record.id, 'first');
    store.setRecordNote(record.id, 'first\nsecond');

    expect(now(record).marks.single.label, 'call');
    expect(now(record).taskIds, [task.id]);
    expect(store.recordsOfTask(task.id), hasLength(1));
    expect(store.noteVersions(record.id).map((v) => v.text), [
      'first',
      'first\nsecond',
    ]);
    expect(store.historyOf(record.id).map((e) => e.type), [
      EventType.timeCreate,
      EventType.timeMark,
      EventType.timeMark,
      EventType.timeLink,
      EventType.timeNote,
      EventType.timeNote,
    ]);

    final made = a.made.length;
    store.linkTask(record.id, task.id);
    store.setRecordNote(record.id, 'first\nsecond');
    store.editMark(record.id, mark, label: 'call');
    store.adjustRecord(record.id, start: now(record).start);
    expect(a.made, hasLength(made), reason: 'nothing changed');

    store.removeMark(record.id, mark);
    store.unlinkTask(record.id, task.id);
    expect(now(record).marks, isEmpty);
    expect(now(record).taskIds, isEmpty);
  });

  test('only tasks can be linked', () {
    final folder = store.create(ItemKind.folder, 'Work')!;
    final record = store.startTimer(tasks: [folder.id, 'missing'])!;
    expect(record.taskIds, isEmpty);
    expect(store.linkTask(record.id, folder.id), isFalse);
  });

  test('a corrected end is kept together with the one before it', () {
    final record = store.startTimer()!;
    a.at(3);
    store.finishTimer(record.id);
    final end = DateTime.utc(2026, 11, 27, 2, 30);
    expect(store.adjustRecord(record.id, end: end), isTrue);

    expect(active(record), const Duration(minutes: 90));
    final change = store.historyOf(record.id).last;
    expect(change.type, EventType.timeAdjust);
    expect(change.data['end'], end.toIso8601String());
    expect(
      (change.data['from'] as Map)['end'],
      DateTime.utc(2026, 11, 27, 3).toIso8601String(),
    );

    expect(
      store.adjustRecord(record.id, end: DateTime.utc(2026, 11, 27)),
      isFalse,
      reason: 'an end before the start',
    );
    expect(store.error, isNull);
    expect(now(record).end, end);
  });

  test('a record over midnight is divided between the days', () {
    // 23:00 to 01:30 in Shanghai, with a pause that spans midnight.
    final record = store.addRecord(
      DateTime.utc(2026, 11, 27, 15),
      DateTime.utc(2026, 11, 27, 17, 30),
    )!;
    store.adjustRecord(
      record.id,
      pauses: [
        Pause(
          DateTime.utc(2026, 11, 27, 15, 45),
          DateTime.utc(2026, 11, 27, 16, 15),
        ),
      ],
    );
    a.clock.now = DateTime.utc(2026, 11, 29);

    expect(store.recordsOn(day), hasLength(1));
    expect(store.recordsOn(day.addDays(1)), hasLength(1));
    expect(store.recordsOn(day.addDays(2)), isEmpty);
    expect(store.timeOn(day), const Duration(minutes: 45));
    expect(store.timeOn(day.addDays(1)), const Duration(minutes: 75));
    expect(store.recordedDates, {day, day.addDays(1)});
    expect(store.timeInWeekOf(day), const Duration(hours: 2));
  });

  test('pauses that overlap or lie outside are not taken off twice', () {
    final record = store.addRecord(
      DateTime.utc(2026, 11, 27, 1),
      DateTime.utc(2026, 11, 27, 2),
    )!;
    DateTime minute(int m) => DateTime.utc(2026, 11, 27, 1, m);
    store.adjustRecord(
      record.id,
      pauses: [
        Pause(minute(-30), minute(10)),
        Pause(minute(5), minute(20)),
        Pause(minute(50), minute(90)),
      ],
    );
    expect(active(record), const Duration(minutes: 30));
  });

  test('starting another record pauses the one being measured', () {
    final first = store.startTimer()!;
    a.at(1, 20);
    final second = store.startTimer()!;
    a.at(1, 30);

    expect(now(first).openPause!.from, DateTime.utc(2026, 11, 27, 1, 20));
    expect(now(second).start, DateTime.utc(2026, 11, 27, 1, 20));
    expect(active(first), const Duration(minutes: 20));
    expect(active(second), const Duration(minutes: 10));
    expect(store.runningRecords.map((r) => r.id), [second.id, first.id]);

    // Going back pauses the second.
    store.resumeTimer(first.id);
    expect(now(second).isPaused, isTrue);
    expect(store.activeRecord!.id, first.id);
    a.at(1, 45);
    expect(active(first), const Duration(minutes: 35));
    expect(active(second), const Duration(minutes: 10));
  });

  test('with all paused, the controls are on the one left last', () {
    final first = store.startTimer()!;
    a.at(1, 10);
    final second = store.startTimer()!;
    a.at(1, 20);
    store.resumeTimer(first.id);
    a.at(1, 30);
    store.pauseTimer(first.id);

    expect(store.runningRecords.map((r) => r.id), [first.id, second.id]);
    store.finishTimer(first.id);
    // What is left stays paused until it is asked for.
    expect(store.activeRecord!.id, second.id);
    expect(store.activeRecord!.isPaused, isTrue);
  });

  test('a record that comes back does not take the timer', () {
    final first = store.startTimer()!;
    a.at(1, 10);
    store.finishTimer(first.id);
    final second = store.startTimer()!;
    a.at(1, 11);
    store.reopenTimer(first.id);

    expect(now(first).isPaused, isTrue);
    expect(store.activeRecord!.id, second.id);
    expect(now(second).isPaused, isFalse);

    store.deleteRecord(second.id);
    store.resumeTimer(first.id);
    store.restoreRecord(second.id);
    expect(now(second).isPaused, isTrue);
    expect(store.activeRecord!.id, first.id);
  });

  test('timers started apart are both measured until one is chosen', () {
    final b = Device(DateTime.utc(2026, 11, 27, 1, 5));
    final one = a.store.startTimer()!;
    final two = b.store.startTimer()!;
    exchange(a, b);
    expect(a.store.runningRecords.where((r) => !r.isPaused), hasLength(2));
    expect(a.store.activeRecord!.id, two.id);

    a.at(1, 10);
    a.store.resumeTimer(one.id);
    exchange(a, b);
    expect(describeRecords(a), describeRecords(b));
    expect(b.store.activeRecord!.id, one.id);
    expect(b.store.record(two.id)!.isPaused, isTrue);
  });

  test('a deleted record leaves the timeline and can come back', () {
    final record = store.startTimer()!;
    store.deleteRecord(record.id);
    expect(store.activeRecord, isNull);
    expect(store.recordsOn(day), isEmpty);
    expect(store.deletedRecords, hasLength(1));
    store.restoreRecord(record.id);
    expect(store.activeRecord!.id, record.id);
  });

  test('a failed write changes nothing and is reported', () {
    a.storage.failing = true;
    expect(store.startTimer(), isNull);
    expect(store.error, contains('disk full'));
    expect(store.activeRecord, isNull);
  });

  test('changes made offline to one record end up the same on both', () {
    final b = Device(DateTime.utc(2026, 11, 27, 1));
    final one = a.store.create(ItemKind.task, 'One')!;
    final two = a.store.create(ItemKind.task, 'Two')!;
    final record = a.store.startTimer()!;
    exchange(a, b);
    expect(describeRecords(a), describeRecords(b));

    a.at(1, 10);
    a.store.pauseTimer(record.id);
    a.store.linkTask(record.id, one.id);
    b.at(1, 20);
    b.store.linkTask(record.id, two.id);
    b.store.markMoment(record.id);
    b.at(1, 30);
    b.store.finishTimer(record.id);
    a.at(1, 40);
    // Too late: by then the other device has finished it.
    a.store.resumeTimer(record.id);
    exchange(a, b);

    expect(describeRecords(a), describeRecords(b));
    final merged = a.store.record(record.id)!;
    // Finished while paused, so it ends at the pause.
    expect(merged.end, DateTime.utc(2026, 11, 27, 1, 10));
    expect(merged.taskIds, [one.id, two.id]);
    expect(merged.marks, hasLength(1));
    // The items are not disturbed by the operations on records.
    expect(a.storage.load().items.map((i) => i.order), [0, 1]);
    expect(describe(a), describe(b));
  });

  test('records are reloaded as they were', () {
    final task = store.create(ItemKind.task, 'Report')!;
    final record = store.startTimer(tasks: [task.id])!;
    a.at(1, 5);
    store.pauseTimer(record.id);
    store.markMoment(record.id);
    store.setRecordNote(record.id, 'text');

    final again = makeStore(a.storage, a.clock);
    expect(fields(again.record(record.id)!), fields(now(record)));
    expect(again.activeRecord!.isPaused, isTrue);
  });

  test('a database of the version before gains the records it was sent', () {
    final directory = Directory.systemTemp.createTempSync('athinkthings');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/data.db';

    final record = store.startTimer()!;
    a.at(2);
    store.finishTimer(record.id);

    // As an earlier version leaves it: it holds the operations it took in from
    // the server, but has no place for records.
    SqliteStorage.open(path)
      ..merge(a.made)
      ..close();
    sqlite3.open(path)
      ..execute('DROP TABLE records')
      ..userVersion = 3
      ..close();

    final upgraded = SqliteStorage.open(path);
    addTearDown(upgraded.close);
    expect(upgraded.load().records.map(fields), [fields(now(record))]);
  });
}
