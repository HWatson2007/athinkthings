import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'apply.dart';
import 'event.dart';
import 'item.dart';
import 'storage.dart';
import 'time_record.dart';

const _schemaVersion = 4;

const _createRecords = '''
  CREATE TABLE records(
    id TEXT PRIMARY KEY,
    started_at TEXT NOT NULL,
    ended_at TEXT,
    pauses TEXT NOT NULL,
    marks TEXT NOT NULL,
    tasks TEXT NOT NULL,
    note TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
  ) STRICT
  ''';

/// `events` has one row for each operation on an item or a time record (its id
/// is in `item_id` either way) and is only appended to; an operation is held
/// once, whatever its source, and `pushed` says whether the sync server is known
/// to have it. `items` and `records` hold each one as it is now, so starting up
/// does not replay history.
const _schema = [
  '''
  CREATE TABLE items(
    id TEXT PRIMARY KEY,
    kind TEXT NOT NULL,
    ord INTEGER NOT NULL,
    parent_id TEXT,
    title TEXT NOT NULL,
    schedule TEXT,
    note TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    completed_at TEXT,
    deleted_at TEXT
  ) STRICT
  ''',
  '''
  CREATE TABLE events(
    seq INTEGER PRIMARY KEY,
    id TEXT NOT NULL,
    at TEXT NOT NULL,
    zone TEXT NOT NULL,
    type TEXT NOT NULL,
    item_id TEXT NOT NULL,
    data TEXT NOT NULL,
    pushed INTEGER NOT NULL DEFAULT 0
  ) STRICT
  ''',
  'CREATE INDEX events_by_item ON events(item_id, seq)',
  'CREATE UNIQUE INDEX events_by_id ON events(id)',
  'CREATE INDEX events_unpushed ON events(seq) WHERE pushed = 0',
  'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT',
  _createRecords,
];

/// The statements that bring a database of version n to version n + 1, at index
/// n - 1.
const _upgrades = [
  [
    // Version 2: an operation can be held only once, so that taking in the
    // operations of another device can be repeated. Ids are random, so a repeat
    // is the same operation and the first copy is kept.
    'DELETE FROM events WHERE seq NOT IN (SELECT min(seq) FROM events GROUP BY id)',
    'CREATE UNIQUE INDEX events_by_id ON events(id)',
  ],
  [
    // Version 3: whether the sync server has the operation. Those made before
    // are not known to be there, so they are sent with the first sync.
    'ALTER TABLE events ADD COLUMN pushed INTEGER NOT NULL DEFAULT 0',
    'CREATE INDEX events_unpushed ON events(seq) WHERE pushed = 0',
  ],
  // Version 4: time records.
  [_createRecords],
];

/// The data in one SQLite database.
class SqliteStorage implements Storage {
  SqliteStorage._(this._db);

  /// Opens the database file, creating it if it does not exist.
  factory SqliteStorage.open(String path) =>
      SqliteStorage._prepare(() => sqlite3.open(path));

  factory SqliteStorage.memory() =>
      SqliteStorage._prepare(sqlite3.openInMemory);

  factory SqliteStorage._prepare(Database Function() open) => _guard(() {
    final db = open();
    try {
      final version = db.userVersion;
      if (version > _schemaVersion) {
        throw StorageException(
          'This data was written by a newer version of aThinkThings.',
        );
      }
      // A change that was reported as saved survives a power cut.
      db.execute('PRAGMA synchronous = FULL');
      final storage = SqliteStorage._(db);
      if (version == 0) {
        storage._transaction(() {
          _schema.forEach(db.execute);
          db.userVersion = _schemaVersion;
        });
      } else if (version < _schemaVersion) {
        storage._transaction(() {
          for (final step in _upgrades.skip(version - 1)) {
            step.forEach(db.execute);
          }
          // Operations on time records may be held already, taken in from
          // another device by a version that did not know them.
          if (version < 4) {
            storage._putRecords(
              replayRecords(storage._events('SELECT * FROM events')).values,
            );
          }
          db.userVersion = _schemaVersion;
        });
      }
      return storage;
    } catch (_) {
      db.close();
      rethrow;
    }
  });

  final Database _db;

  late final _insertEvent = _db.prepare(
    'INSERT INTO events(id, at, zone, type, item_id, data) '
    'VALUES (?, ?, ?, ?, ?, ?)',
  );

  late final _mergeEvent = _db.prepare(
    'INSERT OR IGNORE INTO events(id, at, zone, type, item_id, data, pushed) '
    'VALUES (?, ?, ?, ?, ?, ?, 1)',
  );

  late final _setPushed = _db.prepare(
    'UPDATE events SET pushed = 1 WHERE id = ? AND pushed = 0',
  );

  late final _putItem = _db.prepare(
    'INSERT OR REPLACE INTO items(id, kind, ord, parent_id, title, schedule, '
    'note, created_at, updated_at, completed_at, deleted_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
  );

  late final _putRecord = _db.prepare(
    'INSERT OR REPLACE INTO records(id, started_at, ended_at, pauses, marks, '
    'tasks, note, created_at, updated_at, deleted_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
  );

  @override
  Snapshot load() => _guard(
    () => (
      items: [
        for (final row in _db.select('SELECT * FROM items ORDER BY ord'))
          _item(row),
      ],
      records: [
        for (final row in _db.select('SELECT * FROM records')) _record(row),
      ],
      settings: {
        for (final row in _db.select('SELECT key, value FROM settings'))
          row['key'] as String: row['value'] as String,
      },
      lastEventAt: _lastEventAt(),
    ),
  );

  /// Compared as times: the text of a time is not always the same length.
  DateTime? _lastEventAt() {
    DateTime? last;
    for (final row in _db.select('SELECT at FROM events')) {
      final at = DateTime.parse(row['at'] as String);
      if (last == null || at.isAfter(last)) last = at;
    }
    return last;
  }

  @override
  void save(LogEvent event, Item item) => _transaction(() {
    _insertEvent.execute(_eventRow(event));
    _putItem.execute(_itemRow(item));
  });

  @override
  void saveRecord(LogEvent event, TimeRecord record) => _transaction(() {
    _insertEvent.execute(_eventRow(event));
    _putRecord.execute(_recordRow(record));
  });

  @override
  void saveSetting(String key, String? value) => _guard(() {
    if (value == null) {
      _db.execute('DELETE FROM settings WHERE key = ?', [key]);
    } else {
      _db.execute('INSERT OR REPLACE INTO settings(key, value) VALUES (?, ?)', [
        key,
        value,
      ]);
    }
  });

  @override
  int merge(Iterable<LogEvent> events) => _transaction(() {
    var added = 0;
    for (final event in events) {
      if (event.itemId == null) continue;
      _mergeEvent.execute(_eventRow(event));
      added += _db.updatedRows;
      // One of this device's own operations coming back from the server.
      _setPushed.execute([event.id]);
    }
    if (added > 0) {
      final all = _events('SELECT * FROM events');
      _db.execute('DELETE FROM items');
      for (final item in replay(all).values) {
        _putItem.execute(_itemRow(item));
      }
      _db.execute('DELETE FROM records');
      _putRecords(replayRecords(all).values);
    }
    return added;
  });

  @override
  List<LogEvent> unpushed(int limit) => _guard(
    () => _events(
      'SELECT * FROM events WHERE pushed = 0 ORDER BY seq LIMIT ?',
      [limit],
    ),
  );

  @override
  int unpushedCount() => _guard(
    () =>
        _db
                .select('SELECT count(*) AS n FROM events WHERE pushed = 0')
                .first['n']
            as int,
  );

  @override
  void markPushed(Iterable<String> ids) => _transaction(() {
    for (final id in ids) {
      _setPushed.execute([id]);
    }
  });

  @override
  void forgetPushed() => _guard(() {
    _db.execute('UPDATE events SET pushed = 0');
  });

  @override
  String? setting(String key) => _guard(() {
    final rows = _db.select('SELECT value FROM settings WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  });

  /// Arrival order differs between devices, so the history is in the order
  /// operations are applied in, not the order they were written here.
  @override
  List<LogEvent> historyOf(String id) => _guard(
    () =>
        _events('SELECT * FROM events WHERE item_id = ?', [id])
          ..sort(compareEvents),
  );

  void _putRecords(Iterable<TimeRecord> records) {
    for (final record in records) {
      _putRecord.execute(_recordRow(record));
    }
  }

  List<LogEvent> _events(String sql, [List<Object?> parameters = const []]) => [
    for (final row in _db.select(sql, parameters))
      LogEvent(
        id: row['id'] as String,
        at: DateTime.parse(row['at'] as String),
        zone: row['zone'] as String,
        type: row['type'] as String,
        itemId: row['item_id'] as String,
        data: jsonDecode(row['data'] as String) as Map<String, Object?>,
      ),
  ];

  /// Fills a new database in a single transaction.
  void fill({
    required Iterable<LogEvent> events,
    required Iterable<Item> items,
    required Map<String, String> settings,
  }) => _transaction(() {
    for (final event in events) {
      _insertEvent.execute(_eventRow(event));
    }
    for (final item in items) {
      _putItem.execute(_itemRow(item));
    }
    settings.forEach(saveSetting);
  });

  /// Whether reading back gives exactly these items and settings, and this many
  /// operations.
  bool holds({
    required Iterable<Item> items,
    required Map<String, String> settings,
    required int eventCount,
  }) => _guard(() {
    String describe(Iterable<Item> items, Map<String, String> settings) =>
        jsonEncode([
          [for (final item in items) _itemRow(item)],
          [
            for (final key in settings.keys.toList()..sort())
              [key, settings[key]],
          ],
        ]);

    final stored = load();
    final count = _db.select('SELECT count(*) AS n FROM events').first['n'];
    return count == eventCount &&
        describe(stored.items, stored.settings) == describe(items, settings);
  });

  void close() {
    _insertEvent.close();
    _mergeEvent.close();
    _setPushed.close();
    _putItem.close();
    _putRecord.close();
    _db.close();
  }

  T _transaction<T>(T Function() body) => _guard(() {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } finally {
      if (!_db.autocommit) _db.execute('ROLLBACK');
    }
  });

  /// Reports database errors without the statement parameters, which can hold
  /// whole notes.
  static T _guard<T>(T Function() body) {
    try {
      return body();
    } on SqliteException catch (error) {
      throw StorageException([error.message, ?error.explanation].join(': '));
    }
  }

  static List<Object?> _eventRow(LogEvent event) => [
    event.id,
    _time(event.at),
    event.zone,
    event.type,
    event.itemId,
    jsonEncode(event.data),
  ];

  static List<Object?> _itemRow(Item item) => [
    item.id,
    item.kind.name,
    item.order,
    item.parentId,
    item.title,
    item.schedule == null ? null : jsonEncode(item.schedule!.toJson()),
    item.note,
    _time(item.createdAt),
    _time(item.updatedAt),
    _time(item.completedAt),
    _time(item.deletedAt),
  ];

  static Item _item(Row row) {
    DateTime? time(String column) {
      final text = row[column] as String?;
      return text == null ? null : DateTime.parse(text);
    }

    final schedule = row['schedule'] as String?;
    return Item(
        id: row['id'] as String,
        kind: ItemKind.values.byName(row['kind'] as String),
        order: row['ord'] as int,
        parentId: row['parent_id'] as String?,
        title: row['title'] as String,
        schedule: schedule == null
            ? null
            : Schedule.fromJson(jsonDecode(schedule)),
        createdAt: time('created_at')!,
      )
      ..note = row['note'] as String
      ..updatedAt = time('updated_at')!
      ..completedAt = time('completed_at')
      ..deletedAt = time('deleted_at');
  }

  static List<Object?> _recordRow(TimeRecord record) => [
    record.id,
    _time(record.start),
    _time(record.end),
    jsonEncode([for (final pause in record.pauses) pause.toJson()]),
    jsonEncode([for (final mark in record.marks) mark.toJson()]),
    jsonEncode(record.taskIds),
    record.note,
    _time(record.createdAt),
    _time(record.updatedAt),
    _time(record.deletedAt),
  ];

  static TimeRecord _record(Row row) {
    DateTime? time(String column) => parseInstant(row[column]);
    List<Object?> list(String column) =>
        jsonDecode(row[column] as String) as List<Object?>;

    return TimeRecord(
        id: row['id'] as String,
        createdAt: time('created_at')!,
        start: time('started_at')!,
        end: time('ended_at'),
      )
      ..pauses = [...list('pauses').map(Pause.fromJson).nonNulls]
      ..marks = [...list('marks').map(Mark.fromJson).nonNulls]
      ..taskIds = [...list('tasks').whereType<String>()]
      ..note = row['note'] as String
      ..updatedAt = time('updated_at')!
      ..deletedAt = time('deleted_at');
  }

  static String? _time(DateTime? time) => time?.toUtc().toIso8601String();
}
