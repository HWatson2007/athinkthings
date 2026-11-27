import 'dart:convert';
import 'dart:io';

import 'event.dart';

/// 同一份数据已被另一个应用实例占用。
class JournalLocked implements Exception {}

/// 事件的持久化接口。
abstract interface class EventSink {
  /// 写入失败时抛出异常。
  void append(LogEvent event);
}

/// 只追加、从不改写的 JSON Lines 日志：每行一条事件。
class Journal implements EventSink {
  Journal._(this.path, this._file, this.events, this.damagedLines);

  final String path;
  final RandomAccessFile _file;

  /// 本进程持有的锁文件句柄。句柄一旦被回收，锁就随之释放，所以必须一直引用着；
  /// 不能存成只写不读的实例字段，发布版编译会把那样的字段删掉。
  /// 另外 fcntl 锁挡不住同一进程内的重复打开，这张表顺带解决了。
  static final _locks = <String, RandomAccessFile>{};

  /// 打开时读到的全部事件。
  final List<LogEvent> events;

  /// 无法解析而被跳过的行数。它们仍原样保留在文件里。
  final int damagedLines;

  /// 上一次写入可能没有以换行结束（例如断电），下一条要另起一行。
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
