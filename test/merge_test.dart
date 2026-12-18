import 'dart:io';
import 'dart:math';

import 'package:athinkthings/data/event.dart';
import 'package:athinkthings/data/item.dart';
import 'package:athinkthings/data/sqlite_storage.dart';
import 'package:athinkthings/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support.dart';

/// One device: its own database and its own clock.
class Device {
  Device(DateTime start) : clock = FakeClock(start), storage = TestStorage() {
    store = makeStore(storage, clock);
  }

  final FakeClock clock;
  final TestStorage storage;
  late final Store store;

  /// The operations made on this device, as it would send them.
  List<LogEvent> get made => storage.events;

  /// Moves the clock to [hour]:[minute] on the day of the tests.
  void at(int hour, [int minute = 0]) =>
      clock.now = DateTime.utc(2026, 11, 27, hour, minute);
}

String fields(Item i) => [
  i.id,
  i.kind.name,
  i.order,
  i.parentId,
  i.title,
  i.note,
  i.completedAt,
  i.deletedAt,
  i.updatedAt,
  i.schedule?.toJson(),
].join('|');

/// Every item as the database holds it. Also checks that what the app holds in
/// memory is the same, since that is what the user sees.
String describe(Device device) {
  final rows = device.storage.load().items;
  for (final row in rows) {
    expect(fields(device.store.item(row.id)!), fields(row));
  }
  return rows.map(fields).join('\n');
}

/// Both devices take in what the other made.
void exchange(Device a, Device b) {
  final fromA = List.of(a.made);
  final fromB = List.of(b.made);
  a.store.merge(fromB);
  b.store.merge(fromA);
}

void main() {
  late Device a;
  late Device b;

  setUp(() {
    a = Device(DateTime.utc(2026, 11, 27, 1));
    b = Device(DateTime.utc(2026, 11, 27, 1));
  });

  test('changes made offline on two devices end up the same on both', () {
    a.at(1, 1);
    final work = a.store.create(ItemKind.folder, 'Work')!;
    a.at(1, 2);
    a.store.create(ItemKind.task, 'Report', parentId: work.id);
    b.at(1, 3);
    final shopping = b.store.create(ItemKind.task, 'Shopping')!;
    b.at(1, 4);
    b.store.rename(shopping.id, 'Groceries');
    b.store.setNote(shopping.id, 'milk');

    exchange(a, b);

    expect(describe(a), describe(b));
    expect(a.store.visibleItems.map((i) => i.title).toSet(), {
      'Work',
      'Report',
      'Groceries',
    });
    // Creation order is the same everywhere and has no gaps or repeats.
    expect(a.storage.load().items.map((i) => i.order), [0, 1, 2]);
    expect(b.store.item(shopping.id)!.note, 'milk');
    expect(a.store.item(shopping.id)!.note, 'milk');
  });

  test('taking in the same operations again changes nothing', () {
    a.at(1, 1);
    a.store.create(ItemKind.task, 'One');
    exchange(a, b);
    final before = describe(b);

    expect(b.store.merge(a.made), 0);
    expect(describe(b), before);
  });

  test('the order and grouping in which operations arrive do not matter', () {
    a.at(1, 1);
    final folder = a.store.create(ItemKind.folder, 'Work')!;
    a.at(1, 2);
    final task = a.store.create(ItemKind.task, 'Report', parentId: folder.id)!;
    b.at(1, 3);
    final other = b.store.create(ItemKind.task, 'Other')!;
    a.at(1, 4);
    a.store.rename(task.id, 'Weekly report');
    b.at(1, 5);
    b.store.setNote(other.id, 'text');
    a.at(1, 6);
    a.store.move(task.id, null);
    a.at(1, 7);
    a.store.delete(folder.id);
    exchange(a, b);

    final all = [...a.made, ...b.made];
    final onceAll = Device(DateTime.utc(2026, 11, 28))..store.merge(all);
    final oneByOne = Device(DateTime.utc(2026, 11, 28));
    for (final event in all.reversed) {
      oneByOne.store.merge([event]);
    }
    final shuffled = Device(DateTime.utc(2026, 11, 28));
    final random = Random(7);
    final rest = List.of(all)..shuffle(random);
    for (var i = 0; i < rest.length; i += 3) {
      shuffled.store.merge(rest.skip(i).take(3));
    }

    expect(describe(onceAll), describe(a));
    expect(describe(oneByOne), describe(a));
    expect(describe(shuffled), describe(a));
  });

  test('a device whose clock is behind still applies what it does after '
      'seeing another operation', () {
    a.at(1, 10);
    final task = a.store.create(ItemKind.task, 'Report')!;
    // The clock of b is ten minutes behind that of a.
    b.at(1, 0);
    b.store.merge(a.made);
    b.store.rename(task.id, 'Weekly report');

    final created = a.made.single;
    final renamed = b.made.single;
    expect(renamed.at.isAfter(created.at), isTrue);

    exchange(a, b);
    expect(a.store.item(task.id)!.title, 'Weekly report');
    expect(describe(a), describe(b));
  });

  test('operations made one after another never share a time', () {
    // Some clocks tick slowly, and a restore is two operations in a row.
    a.store.create(ItemKind.task, 'One');
    a.store.create(ItemKind.task, 'Two');
    final folder = a.store.create(ItemKind.folder, 'Folder')!;
    a.store.delete(folder.id);
    a.store.restore(folder.id);

    final times = a.made.map((e) => e.at).toList();
    for (var i = 1; i < times.length; i++) {
      expect(times[i].isAfter(times[i - 1]), isTrue, reason: 'operation $i');
    }
  });

  test('moves that cross on two devices are settled the same way', () {
    a.at(1, 1);
    final first = a.store.create(ItemKind.folder, 'First')!;
    final second = a.store.create(ItemKind.folder, 'Second')!;
    exchange(a, b);

    // Each device puts its folder inside the other: together that is a loop.
    a.at(1, 5);
    expect(a.store.move(first.id, second.id), isTrue);
    b.at(1, 6);
    expect(b.store.move(second.id, first.id), isTrue);
    exchange(a, b);

    expect(describe(a), describe(b));
    // The earlier move applies and the later one no longer can.
    expect(a.store.item(first.id)!.parentId, second.id);
    expect(a.store.item(second.id)!.parentId, isNull);
  });

  test('edits to one note on two devices both stay as revisions', () {
    a.at(1, 1);
    final task = a.store.create(ItemKind.task, 'Report')!;
    exchange(a, b);

    a.at(1, 5);
    a.store.setNote(task.id, 'from a');
    b.at(1, 6);
    b.store.setNote(task.id, 'from b');
    exchange(a, b);

    for (final device in [a, b]) {
      expect(device.store.item(task.id)!.note, 'from b');
      expect(device.store.noteVersions(task.id).map((v) => v.text), [
        'from a',
        'from b',
      ]);
    }
    expect(describe(a), describe(b));
  });

  test('deleting on one device and renaming on another both apply', () {
    a.at(1, 1);
    final task = a.store.create(ItemKind.task, 'Report')!;
    exchange(a, b);

    a.at(1, 5);
    a.store.delete(task.id);
    b.at(1, 6);
    b.store.rename(task.id, 'Weekly report');
    exchange(a, b);

    expect(describe(a), describe(b));
    final item = a.store.item(task.id)!;
    expect(item.title, 'Weekly report');
    expect(item.deletedAt, isNotNull);
  });

  test(
    'history is in the order operations apply, not the order they arrived',
    () {
      a.at(1, 1);
      final task = a.store.create(ItemKind.task, 'Report')!;
      exchange(a, b);

      a.at(2);
      a.store.rename(task.id, 'by a');
      b.at(3);
      b.store.rename(task.id, 'by b');
      // b takes in the earlier operation of a after its own later one.
      exchange(a, b);

      for (final device in [a, b]) {
        expect(device.store.historyOf(task.id).map((e) => e.data['title']), [
          'Report',
          'by a',
          'by b',
        ]);
        expect(device.store.item(task.id)!.title, 'by b');
      }
    },
  );

  test('operations that cannot be stored or understood are ignored', () {
    final stray = LogEvent(
      id: 'stray',
      at: DateTime.utc(2026, 11, 27, 1),
      zone: 'UTC',
      type: EventType.rename,
    );
    final unknown = LogEvent(
      id: 'unknown',
      at: DateTime.utc(2026, 11, 27, 1),
      zone: 'UTC',
      type: 'item.from-a-newer-version',
      itemId: 'nothing',
    );
    expect(a.store.merge([stray]), 0);
    // Held, so that a newer version of the app can use it, but it changes nothing.
    expect(a.store.merge([unknown]), 1);
    expect(a.storage.load().items, isEmpty);
  });

  group('upgrading a version 1 database', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('att_merge'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps the data and then holds each operation once', () {
      final path = '${dir.path}/athinkthings.db';
      // The tables as version 1 made them, so this does not follow the code.
      final old = sqlite3.open(path);
      old.execute('''
        CREATE TABLE items(
          id TEXT PRIMARY KEY, kind TEXT NOT NULL, ord INTEGER NOT NULL,
          parent_id TEXT, title TEXT NOT NULL, schedule TEXT, note TEXT NOT NULL,
          created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
          completed_at TEXT, deleted_at TEXT) STRICT''');
      old.execute('''
        CREATE TABLE events(
          seq INTEGER PRIMARY KEY, id TEXT NOT NULL, at TEXT NOT NULL,
          zone TEXT NOT NULL, type TEXT NOT NULL, item_id TEXT NOT NULL,
          data TEXT NOT NULL) STRICT''');
      old.execute(
        'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT',
      );
      old.execute(
        "INSERT INTO items VALUES ('t1', 'task', 0, NULL, 'Report', NULL, '', "
        "'2026-11-27T01:00:00.000000Z', '2026-11-27T01:00:00.000000Z', NULL, NULL)",
      );
      for (final id in ['e1', 'e1']) {
        old.execute(
          "INSERT INTO events(id, at, zone, type, item_id, data) VALUES "
          "('$id', '2026-11-27T01:00:00.000000Z', 'UTC', 'item.create', 't1', "
          '\'{"kind":"task","title":"Report"}\')',
        );
      }
      old.userVersion = 1;
      old.close();

      final storage = SqliteStorage.open(path);
      addTearDown(storage.close);
      final loaded = storage.load();
      expect(loaded.items.single.title, 'Report');
      expect(loaded.lastEventAt, DateTime.utc(2026, 11, 27, 1));
      expect(storage.historyOf('t1'), hasLength(1));
      // The same operation again is recognised.
      expect(
        storage.merge([
          LogEvent(
            id: 'e1',
            at: DateTime.utc(2026, 11, 27, 1),
            zone: 'UTC',
            type: EventType.create,
            itemId: 't1',
            data: {'kind': 'task', 'title': 'Report'},
          ),
        ]),
        0,
      );

      final check = sqlite3.open(path);
      addTearDown(check.close);
      expect(check.userVersion, 2);
    });
  });
}
