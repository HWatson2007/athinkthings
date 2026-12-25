import 'dart:convert';
import 'dart:io';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/core/timezone.dart';
import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/open_data.dart';
import 'package:athinkthings/data/storage.dart';
import 'package:athinkthings/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support.dart';

/// One line of a journal as earlier versions wrote it.
String line(
  int hour,
  String type, [
  String? item,
  Map<String, Object?> data = const {},
]) => jsonEncode({
  'v': 1,
  'id': 'event$hour',
  'at': DateTime.utc(2026, 11, 20, hour).toIso8601String(),
  'tz': 'Europe/Paris',
  'type': type,
  'item': ?item,
  if (data.isNotEmpty) 'data': data,
});

void main() {
  late Directory dir;
  OpenData? data;
  late DateTime now;
  final zones = ZoneDatabase();

  File file(String name) => File('${dir.path}/$name');

  Store open() {
    data = OpenData.open(dir.path);
    return Store(
      storage: data!.storage,
      zones: zones,
      systemZoneName: 'Asia/Shanghai',
      clock: () => now,
    );
  }

  void close() {
    data?.close();
    data = null;
  }

  Store reopen() {
    close();
    return open();
  }

  /// A second connection to the database, to look at it from outside.
  T inspect<T>(T Function(Database db) body) {
    final db = sqlite3.open('${dir.path}/$databaseName');
    try {
      return body(db);
    } finally {
      db.close();
    }
  }

  int count(String table) => inspect(
    (db) => db.select('SELECT count(*) AS n FROM $table').first['n'] as int,
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('att_store');
    now = DateTime.utc(2026, 11, 27, 1);
  });

  tearDown(() {
    close();
    dir.deleteSync(recursive: true);
  });

  test('records when each operation happened and reloads the same state', () {
    var store = open();
    final folder = store.create(ItemKind.folder, 'Work')!;
    now = DateTime.utc(2026, 11, 27, 1, 30);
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
    expect(loaded.createdAt, DateTime.utc(2026, 11, 27, 1, 30));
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

  test('follows the zone of the system unless one was chosen', () {
    final store = open();
    var notified = 0;
    store.addListener(() => notified++);

    store.followSystemZone('Europe/Paris');
    expect(store.zone.name, 'Europe/Paris');
    expect(notified, 1);
    store.followSystemZone('Europe/Paris');
    expect(notified, 1);

    store.setZoneSetting('America/New_York');
    store.followSystemZone('Asia/Tokyo');
    expect(store.zone.name, 'America/New_York');
    store.setZoneSetting(null);
    expect(store.zone.name, 'Asia/Tokyo');
  });

  test('done tasks sink: in their folder and among all-day entries', () {
    var store = open();
    final date = CivilDate(2026, 11, 27);
    Item add(String title, [int? minutes]) => store.create(
      ItemKind.task,
      title,
      schedule: store.scheduleFor(date, minutes),
    )!;
    final first = add('first');
    add('second');
    final early = add('early', 9 * 60);
    add('late', 10 * 60);
    store.create(ItemKind.folder, 'box');
    List<String> agenda() => [
      for (final entry in store.agenda(date)) entry.item.title,
    ];
    List<String> root() => [
      for (final item in store.children(null)) item.title,
    ];

    store.setDone(first.id, true);
    store.setDone(early.id, true);
    // The timeline keeps its order of time.
    expect(agenda(), ['second', 'first', 'early', 'late']);
    expect(root(), ['box', 'second', 'late', 'first', 'early']);

    store = reopen();
    expect(agenda(), ['second', 'first', 'early', 'late']);
    expect(root(), ['box', 'second', 'late', 'first', 'early']);

    store.setDone(first.id, false);
    expect(agenda(), ['first', 'second', 'early', 'late']);
    expect(root(), ['box', 'first', 'second', 'late', 'early']);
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

  test('folder contents follow moves, also after reloading', () {
    var store = open();
    final a = store.create(ItemKind.folder, 'a')!;
    final b = store.create(ItemKind.folder, 'b')!;
    final task = store.create(ItemKind.task, 'task', parentId: a.id)!;
    List<String> titles(String? folder) => [
      for (final item in store.children(folder)) item.title,
    ];

    store.move(task.id, b.id);
    expect(titles(a.id), isEmpty);
    expect(titles(b.id), ['task']);
    // The same object is updated, so views holding it see the change.
    expect(task.parentId, b.id);

    store.move(b.id, a.id);
    store.move(task.id, null);
    store = reopen();
    expect(titles(null), ['a', 'task']);
    expect(titles(a.id), ['b']);
    expect(titles(b.id), isEmpty);
  });

  test('settings keep only their current value', () {
    var store = open();
    store.setTheme(ThemeSetting.dark);
    store.setTheme(ThemeSetting.light);
    store.setZoneSetting('Europe/Paris');
    expect(count('events'), 0);
    expect(count('settings'), 2);

    store = reopen();
    expect(store.theme, ThemeSetting.light);
    expect(store.zone.name, 'Europe/Paris');
    store.setZoneSetting(null);
    expect(count('settings'), 1);
  });

  test('imports the journal of an earlier version', () {
    final journal = [
      line(1, EventType.create, 'f', {'kind': 'folder', 'title': 'Work'}),
      line(2, EventType.create, 't', {
        'kind': 'task',
        'title': 'Report',
        'parent': 'f',
        'schedule': {'date': '2026-11-27'},
      }),
      line(3, EventType.setting, null, {'key': 'theme', 'value': 'dark'}),
      line(4, EventType.rename, 't', {'title': 'Weekly report'}),
      line(5, EventType.note, 't', {'text': 'first'}),
      line(6, EventType.complete, 't'),
      line(7, EventType.setting, null, {'key': 'theme', 'value': 'light'}),
      line(8, EventType.setting, null, {
        'key': 'timezone',
        'value': 'Europe/Paris',
      }),
      line(9, EventType.setting, null, {'key': 'timezone', 'value': null}),
      line(10, EventType.note, 't', {'text': 'second'}),
      line(11, 'item.from-the-future', 't'),
      line(12, EventType.create, 'gone', {'kind': 'task', 'title': 'Gone'}),
      line(13, EventType.delete, 'gone'),
      '{"v":1,"id":"torn","at',
    ].join('\n');
    file(journalName).writeAsStringSync(journal);

    var store = open();
    expect(data!.notice, contains('skipped while importing: 1'));
    expect(file(journalName).existsSync(), isFalse);
    expect(file('$journalName.bak').readAsStringSync(), journal);

    void check() {
      final task = store.item('t')!;
      expect(task.title, 'Weekly report');
      expect(task.parentId, 'f');
      expect(task.note, 'second');
      expect(task.schedule, AllDay(CivilDate(2026, 11, 27)));
      expect(task.createdAt, DateTime.utc(2026, 11, 20, 2));
      expect(task.completedAt, DateTime.utc(2026, 11, 20, 6));
      expect(task.updatedAt, DateTime.utc(2026, 11, 20, 10));
      expect(store.deletedItems.single.id, 'gone');
      expect(store.historyOf('t').map((e) => e.type), [
        EventType.create,
        EventType.rename,
        EventType.note,
        EventType.complete,
        EventType.note,
      ]);
      expect(store.historyOf('t').first.zone, 'Europe/Paris');
      expect(store.noteVersions('t').map((v) => v.text), ['first', 'second']);
      expect(store.theme, ThemeSetting.light);
      expect(store.zoneSetting, isNull);
    }

    check();
    // Three creations and five changes; settings and the unknown type are left out.
    expect(count('events'), 8);
    store = reopen();
    expect(data!.notice, isNull);
    check();

    // New items continue the creation order, which shows once none is done.
    store.create(ItemKind.task, 'New', parentId: 'f');
    store.setDone('t', false);
    expect(store.children('f').map((i) => i.title), ['Weekly report', 'New']);
  });

  test('a failed import leaves the journal as it was', () {
    final journal = line(1, EventType.create, 't', {
      'kind': 'task',
      'title': 'Kept',
    });
    file(journalName).writeAsStringSync(journal);
    // A directory where the new database would be built.
    final blocker = Directory('${dir.path}/$databaseName.importing')
      ..createSync();

    expect(open, throwsA(isA<StorageException>()));
    expect(file(journalName).readAsStringSync(), journal);
    expect(file(databaseName).existsSync(), isFalse);

    // The lock was released, so a later attempt works.
    blocker.deleteSync();
    expect(open().children(null).single.title, 'Kept');
  });

  test('importing does not overwrite an earlier backup', () {
    file('$journalName.bak').writeAsStringSync('older');
    file(journalName).writeAsStringSync('');
    open();
    expect(file('$journalName.bak').readAsStringSync(), 'older');
    expect(file('$journalName.bak2').existsSync(), isTrue);
  });

  test('a journal written after the import is reported, not read', () {
    open().create(ItemKind.task, 'current');
    close();
    file(journalName).writeAsStringSync(
      line(1, EventType.create, 't', {'kind': 'task', 'title': 'stray'}),
    );

    final store = open();
    expect(store.children(null).map((i) => i.title), ['current']);
    expect(data!.notice, contains('is not read'));
    expect(file(journalName).existsSync(), isTrue);
  });

  test('data from a newer version is not opened', () {
    open();
    close();
    inspect((db) => db.userVersion = 99);
    expect(open, throwsA(isA<StorageException>()));
  });

  test('the same data cannot be opened twice', () {
    open();
    expect(() => OpenData.open(dir.path), throwsA(isA<DataLocked>()));
  });

  test('an operation and its item are saved together or not at all', () {
    var store = open();
    final task = store.create(ItemKind.task, 'before')!;
    // Fails the second of the two writes.
    inspect(
      (db) => db.execute(
        'CREATE TRIGGER refuse BEFORE INSERT ON items '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );

    expect(store.rename(task.id, 'after'), isFalse);
    expect(store.error, contains('disk full'));
    expect(task.title, 'before');
    expect(count('events'), 1);

    store = reopen();
    expect(store.item(task.id)!.title, 'before');
    expect(store.historyOf(task.id), hasLength(1));
  });

  test('a failed write leaves state unchanged and reports it', () {
    final storage = TestStorage()..failing = true;
    final store = Store(storage: storage, zones: zones, systemZoneName: 'UTC');
    expect(store.create(ItemKind.task, 'Alpha'), isNull);
    expect(store.children(null), isEmpty);
    expect(store.error, contains('disk full'));

    expect(store.setTheme(ThemeSetting.dark), isFalse);
    expect(store.theme, ThemeSetting.system);
  });
}
