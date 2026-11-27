import 'dart:convert';
import 'dart:io';

import 'event.dart';

/// Another instance of the app already holds this data.
class JournalLocked implements Exception {}

/// Where events are persisted.
abstract interface class EventSink {
  /// Throws if the event could not be written.
  void append(LogEvent event);
}

/// A JSON Lines log, one event per line, appended to and never rewritten.
class Journal implements EventSink {
  Journal._(this.path, this._file, this.events, this.damagedLines);

  final String path;
  final RandomAccessFile _file;

  /// Lock file handles held by this process. A lock is released when its handle is
  /// collected, and release builds drop write-only fields, so the handles live here.
  /// fcntl locks also do not stop a second open within one process; this map does.
  static final _locks = <String, RandomAccessFile>{};

  /// All events read when the journal was opened.
  final List<LogEvent> events;

  /// Number of unreadable lines skipped. They remain in the file as they were.
  final int damagedLines;

  /// The last write may lack a newline (power loss, say); start the next one on a new line.
  bool _needsNewline = false;

  static Journal open(String path) {
    if (_locks.containsKey(path)) throw JournalLocked();
    final file = File(path);
    file.parent.createSync(recursive: true);

    final lock = File('$path.lock').openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.exclusive);
    } on FileSystemException {
      lock.closeSync();
      throw JournalLocked();
    }

    try {
      final bytes = file.existsSync() ? file.readAsBytesSync() : <int>[];
      final events = <LogEvent>[];
      var damaged = 0;
      final text = utf8.decode(bytes, allowMalformed: true);
      for (final line in text.split('\n')) {
        if (line.trim().isEmpty) continue;
        final event = LogEvent.tryDecode(line);
        if (event == null) {
          damaged++;
        } else {
          events.add(event);
        }
      }
      final journal = Journal._(
        path,
        file.openSync(mode: FileMode.append),
        events,
        damaged,
      );
      journal._needsNewline = bytes.isNotEmpty && bytes.last != 0x0a;
      _locks[path] = lock;
      return journal;
    } catch (_) {
      lock.closeSync();
      rethrow;
    }
  }

  @override
  void append(LogEvent event) {
    final prefix = _needsNewline ? '\n' : '';
    _needsNewline = true;
    _file.writeStringSync('$prefix${event.encode()}\n');
    _file.flushSync();
    _needsNewline = false;
  }

  void close() {
    _file.closeSync();
    _locks.remove(path)?.closeSync();
  }
}
