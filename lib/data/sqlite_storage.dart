import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'event.dart';
import 'item.dart';
import 'storage.dart';

const _schemaVersion = 1;

/// `events` has one row for each operation on an item and is only appended to.
/// `items` holds each item as it is now, so starting up does not replay history.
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
    data TEXT NOT NULL
  ) STRICT
  ''',
  'CREATE INDEX events_by_item ON events(item_id, seq)',
  'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT',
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

  late final _putItem = _db.prepare(
    'INSERT OR REPLACE INTO items(id, kind, ord, parent_id, title, schedule, '
    'note, created_at, updated_at, completed_at, deleted_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
  );

  @override
  Snapshot load() => _guard(
    () => (
      items: [
        for (final row in _db.select('SELECT * FROM items ORDER BY ord'))
          _item(row),
      ],
      settings: {
        for (final row in _db.select('SELECT key, value FROM settings'))
          row['key'] as String: row['value'] as String,
      },
    ),
  );

  @override
  void save(LogEvent event, Item item) => _transaction(() {
    _insertEvent.execute(_eventRow(event));
    _putItem.execute(_itemRow(item));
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
  List<LogEvent> historyOf(String itemId) => _guard(
    () => [
      for (final row in _db.select(
        'SELECT id, at, zone, type, data FROM events '
        'WHERE item_id = ? ORDER BY seq',
        [itemId],
      ))
        LogEvent(
          id: row['id'] as String,
          at: DateTime.parse(row['at'] as String),
          zone: row['zone'] as String,
          type: row['type'] as String,
          itemId: itemId,
          data: jsonDecode(row['data'] as String) as Map<String, Object?>,
        ),
    ],
  );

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
    _putItem.close();
    _db.close();
  }

  void _transaction(void Function() body) => _guard(() {
    _db.execute('BEGIN IMMEDIATE');
    try {
      body();
      _db.execute('COMMIT');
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

  static String? _time(DateTime? time) => time?.toUtc().toIso8601String();
}
