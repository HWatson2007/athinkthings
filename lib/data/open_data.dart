import 'dart:io';

import 'apply.dart';
import 'event.dart';
import 'item.dart';
import 'journal.dart';
import 'sqlite_storage.dart';
import 'storage.dart';

const databaseName = 'athinkthings.db';
const journalName = 'journal.jsonl';

/// Another instance of the app already holds this data.
class DataLocked implements Exception {}

/// The data of one directory, held by this process until closed.
class OpenData {
  OpenData._(this._directory, this.storage, this.notice);

  final String _directory;
  final SqliteStorage storage;

  /// Something the user should be told about, or null.
  final String? notice;

  /// Lock file handles held by this process. A lock is released when its handle is
  /// collected, and release builds drop write-only fields, so the handles live here.
  /// fcntl locks also do not stop a second open within one process; this map does.
  static final _locks = <String, RandomAccessFile>{};

  /// Opens the database in [directory], first importing a journal left by an
  /// earlier version.
  static OpenData open(String directory) {
    if (_locks.containsKey(directory)) throw DataLocked();
    Directory(directory).createSync(recursive: true);

    // Named after the journal so that earlier versions, which take the same
    // lock, cannot run on this data at the same time.
    final lock = File('$directory/$journalName.lock')
        .openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.exclusive);
    } on FileSystemException {
      lock.closeSync();
      throw DataLocked();
    }

    try {
      final database = '$directory/$databaseName';
      final journal = File('$directory/$journalName');
      String? notice;
      if (!File(database).existsSync()) {
        if (journal.existsSync()) notice = _import(journal, database);
      } else if (journal.existsSync() && journal.lengthSync() > 0) {
        notice =
            '${journal.path} is not read: the data is now in $databaseName. '
            'Changes made with an earlier version are not shown here.';
      }
      final data = OpenData._(directory, SqliteStorage.open(database), notice);
      _locks[directory] = lock;
      return data;
    } catch (_) {
      lock.closeSync();
      rethrow;
    }
  }

  void close() {
    storage.close();
    _locks.remove(_directory)?.closeSync();
  }

  /// Builds the database from the journal, then sets the journal aside. The
  /// database only appears under its name once it has been checked, so a failed
  /// import leaves the journal as the data. Returns a notice, or null.
  static String? _import(File journal, String database) {
    final read = readJournal(journal);
    final items = <String, Item>{};
    final events = <LogEvent>[];
    final settings = <String, String>{};
    for (final event in read.events) {
      if (event.type == EventType.setting) {
        // Only the latest value is kept.
        final key = event.data['key'];
        final value = event.data['value'];
        if (key is! String) continue;
        if (value is String) {
          settings[key] = value;
        } else {
          settings.remove(key);
        }
        continue;
      }
      final next = applyEvent(items, event);
      if (next == null) continue;
      items[next.id] = next;
      events.add(event);
    }

    final partial = '$database.importing';
    // Left over from an import that was interrupted.
    for (final path in [partial, '$partial-journal']) {
      if (File(path).existsSync()) File(path).deleteSync();
    }
    final storage = SqliteStorage.open(partial);
    try {
      storage.fill(events: events, items: items.values, settings: settings);
      if (!storage.holds(
        items: items.values,
        settings: settings,
        eventCount: events.length,
      )) {
        throw StorageException(
          'The imported data does not match ${journal.path}.',
        );
      }
    } finally {
      storage.close();
    }

    var backup = '${journal.path}.bak';
    for (var n = 2; File(backup).existsSync(); n++) {
      backup = '${journal.path}.bak$n';
    }
    File(partial).renameSync(database);
    journal.renameSync(backup);

    return read.damagedLines == 0
        ? null
        : 'Unreadable lines skipped while importing: ${read.damagedLines}. '
              'They are still in $backup.';
  }
}
