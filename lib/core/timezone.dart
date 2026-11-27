/// 直接读取系统的 IANA 时区数据库（TZif，RFC 8536）。
///
/// 时区规则随系统的 tzdata 软件包更新，应用本身不内置任何时区数据。
///
/// 约定：「墙上时间」用 `DateTime.utc(...)` 的各个字段表示，它不是真正的 UTC 时刻。
library;

import 'dart:io';
import 'dart:typed_data';

import 'civil_date.dart';

class Zone {
  Zone._(
    this.name,
    this._transitions,
    this._transitionOffsets,
    this._initialOffset,
    this._rule,
  );

  /// 固定偏移的时区（UTC 以及加载失败时的兜底）。
  Zone.fixed(this.name, [int offsetSeconds = 0])
    : _transitions = const [],
      _transitionOffsets = const [],
      _initialOffset = offsetSeconds,
      _rule = null;

  final String name;
  final List<int> _transitions;
  final List<int> _transitionOffsets;
  final int _initialOffset;

  /// 最后一次跳变之后适用的 POSIX TZ 规则。
  final _PosixRule? _rule;

  static Zone parse(String name, Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    var pos = 0;

    ({int version, List<int> counts}) header() {
      if (bytes.length < pos + 44 ||
          String.fromCharCodes(bytes, pos, pos + 4) != 'TZif') {
        throw FormatException('不是 TZif 文件: $name');
      }
      final version = bytes[pos + 4];
      final counts = [
        for (var i = 0; i < 6; i++) data.getUint32(pos + 20 + i * 4),
      ];
      pos += 44;
      return (version: version, counts: counts);
    }

    var head = header();
    var timeSize = 4;
    if (head.version >= 0x32) {
      // 版本 2 及以上：跳过 32 位数据块，改读 64 位数据块。
      final [isUt, isStd, leap, times, types, chars] = head.counts;
      pos += times * 5 + types * 6 + chars + leap * 8 + isStd + isUt;
      head = header();
      timeSize = 8;
    }
    final [isUt, isStd, leap, times, types, chars] = head.counts;

    final transitions = List<int>.generate(
      times,
      (i) => timeSize == 8
          ? data.getInt64(pos + i * 8)
          : data.getInt32(pos + i * 4),
    );
    pos += times * timeSize;
    final indexes = bytes.sublist(pos, pos + times);
    pos += times;
    final offsets = List<int>.generate(
      types,
      (i) => data.getInt32(pos + i * 6),
    );
    pos += types * 6 + chars + leap * (timeSize + 4) + isStd + isUt;

    _PosixRule? rule;
    if (timeSize == 8 && pos < bytes.length && bytes[pos] == 0x0a) {
      final end = bytes.indexOf(0x0a, pos + 1);
      if (end > pos + 1) {
        rule = _PosixRule.tryParse(String.fromCharCodes(bytes, pos + 1, end));
      }
    }

    return Zone._(
      name,
      transitions,
      [for (final i in indexes) offsets[i]],
      offsets.isEmpty ? 0 : offsets.first,
      rule,
    );
  }

  int _offsetSeconds(int t) {
    if (_transitions.isEmpty) return _rule?.offsetAt(t) ?? _initialOffset;
    if (t < _transitions.first) return _initialOffset;
    if (t >= _transitions.last) {
      return _rule?.offsetAt(t) ?? _transitionOffsets.last;
    }
    var low = 0;
    var high = _transitions.length - 1;
    while (high - low > 1) {
      final mid = (low + high) >> 1;
      if (_transitions[mid] <= t) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return _transitionOffsets[low];
  }

  /// [instant] 这一时刻相对 UTC 的偏移（东为正）。
  Duration offsetAt(DateTime instant) =>
      Duration(seconds: _offsetSeconds(_epochSeconds(instant)));

  /// 把一个时刻换算成本时区的墙上时间。
  DateTime toWall(DateTime instant) => instant.toUtc().add(offsetAt(instant));

  /// 把本时区的墙上时间换算成时刻。
  ///
  /// 夏令时回拨造成的重复时间取较早的一次；跳过的时间顺延到跳变之后。
  DateTime instantOf(CivilDate date, int minutes) {
    final wall = DateTime.utc(
      date.year,
      date.month,
      date.day,
      minutes ~/ 60,
      minutes % 60,
    );
    final naive = _epochSeconds(wall);
    final before = _offsetSeconds(naive - 86400);
    final after = _offsetSeconds(naive + 86400);
    final candidates = [
      naive - before,
      naive - after,
    ].where((t) => _offsetSeconds(t) == naive - t).toList()..sort();
    final result = candidates.isEmpty ? naive - before : candidates.first;
    return DateTime.fromMillisecondsSinceEpoch(result * 1000, isUtc: true);
  }

  static int _epochSeconds(DateTime t) =>
      (t.millisecondsSinceEpoch / 1000).floor();
}

/// 形如 `PST8PDT,M3.2.0,M11.1.0` 的规则。
class _PosixRule {
  _PosixRule(this.standard, [this.daylight, this.start, this.end]);

  final int standard;
  final int? daylight;
  final _DayRule? start;
  final _DayRule? end;

  static final _pattern = RegExp(
    r'^(?:<[^>]+>|[A-Za-z]+)([+-]?[\d:]+)'
    r'(?:(?:<[^>]+>|[A-Za-z]+)([+-]?[\d:]+)?'
    r',([^,/]+)(?:/([+-]?[\d:]+))?'
    r',([^,/]+)(?:/([+-]?[\d:]+))?)?$',
  );

  static _PosixRule? tryParse(String source) {
    final m = _pattern.firstMatch(source);
    if (m == null) return null;
    // POSIX 的符号与常用写法相反：正数表示在 UTC 以西。
    final standard = -_seconds(m[1]!);
    if (m[3] == null) return _PosixRule(standard);
    final daylight = m[2] == null ? standard + 3600 : -_seconds(m[2]!);
    final start = _DayRule.tryParse(m[3]!, m[4]);
    final end = _DayRule.tryParse(m[5]!, m[6]);
    if (start == null || end == null) return null;
    return _PosixRule(standard, daylight, start, end);
  }

  static int _seconds(String source) {
    final negative = source.startsWith('-');
    final parts = source.replaceFirst(RegExp(r'^[+-]'), '').split(':');
    var total = 0;
    for (var i = 0; i < 3; i++) {
      total = total * 60 + (i < parts.length ? int.parse(parts[i]) : 0);
    }
    return negative ? -total : total;
  }

  int offsetAt(int t) {
    final dst = daylight;
    if (dst == null) return standard;
    final year = DateTime.fromMillisecondsSinceEpoch(
      (t + standard) * 1000,
      isUtc: true,
    ).year;
    final from = start!.localSeconds(year) - standard;
    final to = end!.localSeconds(year) - dst;
    // from > to 说明夏令时跨年（南半球）。
    final inDaylight = from < to ? t >= from && t < to : t >= from || t < to;
    return inDaylight ? dst : standard;
  }
}

class _DayRule {
  _DayRule(this.kind, this.a, this.b, this.c, this.time);

  /// `J`：不计 2 月 29 日的年内序号；`N`：从 0 起的年内序号；`M`：月.周.星期。
  final String kind;
  final int a;
  final int b;
  final int c;
  final int time;

  static _DayRule? tryParse(String day, String? time) {
    final seconds = time == null ? 7200 : _PosixRule._seconds(time);
    final month = RegExp(r'^M(\d+)\.(\d)\.(\d)$').firstMatch(day);
    if (month != null) {
      return _DayRule(
        'M',
        int.parse(month[1]!),
        int.parse(month[2]!),
        int.parse(month[3]!),
        seconds,
      );
    }
    final julian = day.startsWith('J');
    final n = int.tryParse(julian ? day.substring(1) : day);
    if (n == null) return null;
    return _DayRule(julian ? 'J' : 'N', n, 0, 0, seconds);
  }

  /// 该规则在 [year] 年对应的本地时间（以“当作 UTC”的秒数表示）。
  int localSeconds(int year) {
    final DateTime date;
    switch (kind) {
      case 'J':
        final leap = DateTime.utc(year, 2, 29).month == 2;
        date = DateTime.utc(year, 1, a + (leap && a >= 60 ? 1 : 0));
      case 'N':
        date = DateTime.utc(year, 1, 1 + a);
      default:
        final firstWeekday = DateTime.utc(year, a, 1).weekday % 7;
        var day = 1 + (c - firstWeekday + 7) % 7 + (b - 1) * 7;
        final lastDay = DateTime.utc(year, a + 1, 0).day;
        while (day > lastDay) {
          day -= 7;
        }
        date = DateTime.utc(year, a, day);
    }
    return date.millisecondsSinceEpoch ~/ 1000 + time;
  }
}

class ZoneDatabase {
  ZoneDatabase({this.root = '/usr/share/zoneinfo'});

  final String root;
  final _cache = <String, Zone?>{};
  List<String>? _names;

  static final _validName = RegExp(r'^[A-Za-z0-9_+\-]+(/[A-Za-z0-9_+\-]+)*$');

  /// 找不到或无法解析时返回 null。
  Zone? find(String name) => _cache.putIfAbsent(name, () {
    // 名称可能来自数据文件，先校验，避免读到数据库目录之外。
    if (!_validName.hasMatch(name)) return null;
    try {
      return Zone.parse(name, File('$root/$name').readAsBytesSync());
    } on Exception {
      return name == 'UTC' ? Zone.fixed('UTC') : null;
    } on RangeError {
      return null;
    }
  });

  /// 供用户选择的时区名称。
  List<String> get names => _names ??= _loadNames();

  List<String> _loadNames() {
    final names = <String>{'UTC'};
    for (final table in ['zone.tab', 'zone1970.tab']) {
      final file = File('$root/$table');
      if (!file.existsSync()) continue;
      for (final line in file.readAsLinesSync()) {
        if (line.startsWith('#')) continue;
        final columns = line.split('\t');
        if (columns.length >= 3) names.add(columns[2]);
      }
      break;
    }
    return names.toList()..sort();
  }

  /// 操作系统当前使用的时区名称。
  String systemZoneName({Map<String, String>? environment}) {
    final env = (environment ?? Platform.environment)['TZ'];
    if (env != null) {
      final name = env.startsWith(':') ? env.substring(1) : env;
      if (find(name) != null) return name;
    }
    try {
      final target = File('/etc/localtime').resolveSymbolicLinksSync();
      final at = target.indexOf('zoneinfo/');
      if (at >= 0) {
        final name = target.substring(at + 'zoneinfo/'.length);
        if (find(name) != null) return name;
      }
    } on FileSystemException {
      // 继续尝试下一种方式。
    }
    try {
      final name = File('/etc/timezone').readAsStringSync().trim();
      if (find(name) != null) return name;
    } on FileSystemException {
      // 使用 UTC。
    }
    return 'UTC';
  }
}
