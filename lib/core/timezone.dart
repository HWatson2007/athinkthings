/// Reads the IANA time zone database directly (TZif, RFC 8536).
///
/// Where the system has one (Linux), its zone rules are used and are updated
/// with its tzdata package. Elsewhere the rules come from a [ZoneArchive] that
/// ships with the app.
///
/// A wall-clock time is held in the fields of a `DateTime.utc(...)`; it is not a real UTC instant.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'civil_date.dart';
import 'zone_archive.dart';

class Zone {
  Zone._(
    this.name,
    this._transitions,
    this._transitionOffsets,
    this._initialOffset,
    this._rule,
  );

  /// A fixed-offset zone (UTC, and the fallback when loading fails).
  Zone.fixed(this.name, [int offsetSeconds = 0])
    : _transitions = const [],
      _transitionOffsets = const [],
      _initialOffset = offsetSeconds,
      _rule = null;

  final String name;
  final List<int> _transitions;
  final List<int> _transitionOffsets;
  final int _initialOffset;

  /// The POSIX TZ rule that applies after the last transition.
  final _PosixRule? _rule;

  static Zone parse(String name, Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    var pos = 0;

    ({int version, List<int> counts}) header() {
      if (bytes.length < pos + 44 ||
          String.fromCharCodes(bytes, pos, pos + 4) != 'TZif') {
        throw FormatException('Not a TZif file: $name');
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
      // Version 2 and later: skip the 32-bit block and read the 64-bit one.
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

  /// Offset from UTC at [instant], positive east of Greenwich.
  Duration offsetAt(DateTime instant) =>
      Duration(seconds: _offsetSeconds(_epochSeconds(instant)));

  /// Converts an instant to wall-clock time in this zone.
  DateTime toWall(DateTime instant) => instant.toUtc().add(offsetAt(instant));

  /// Converts a wall-clock time in this zone to an instant.
  ///
  /// A time repeated by a DST fall-back resolves to the earlier one; a skipped time moves past the gap.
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

/// A rule such as `PST8PDT,M3.2.0,M11.1.0`.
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
    // POSIX signs are inverted: a positive value is west of UTC.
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
    // from > to means daylight time spans the new year (southern hemisphere).
    final inDaylight = from < to ? t >= from && t < to : t >= from || t < to;
    return inDaylight ? dst : standard;
  }
}

class _DayRule {
  _DayRule(this.kind, this.a, this.b, this.c, this.time);

  /// `J`: day of year, never counting Feb 29; `N`: zero-based day of year; `M`: month.week.weekday.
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

  /// Local time of the rule in [year], as seconds counted as if it were UTC.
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
  ZoneDatabase({String root = '/usr/share/zoneinfo'})
    : _file = ((name) {
        final file = File('$root/$name');
        return file.existsSync() ? file.readAsBytesSync() : null;
      });

  /// Reads the rules from [archive], for systems without a zoneinfo directory.
  ZoneDatabase.bundled(ZoneArchive archive) : _file = archive.read;

  /// The content of a file of the zoneinfo directory, or null if it is absent.
  final Uint8List? Function(String name) _file;
  final _cache = <String, Zone?>{};
  List<String>? _names;

  static final _validName = RegExp(r'^[A-Za-z0-9_+\-]+(/[A-Za-z0-9_+\-]+)*$');

  /// Returns null when the zone is missing or cannot be parsed.
  Zone? find(String name) => _cache.putIfAbsent(name, () {
    // Names may come from the data file; validate them so nothing outside the database is read.
    if (!_validName.hasMatch(name)) return null;
    try {
      final bytes = _file(name);
      if (bytes != null) return Zone.parse(name, bytes);
    } on Exception {
      // Treated like a missing file.
    } on RangeError {
      return null;
    }
    return name == 'UTC' ? Zone.fixed('UTC') : null;
  });

  /// Zone names offered to the user.
  List<String> get names => _names ??= _loadNames();

  List<String> _loadNames() {
    final names = <String>{'UTC'};
    for (final table in ['zone.tab', 'zone1970.tab']) {
      final bytes = _file(table);
      if (bytes == null) continue;
      for (final line in const LineSplitter().convert(
        utf8.decode(bytes, allowMalformed: true),
      )) {
        if (line.startsWith('#')) continue;
        final columns = line.split('\t');
        if (columns.length >= 3) names.add(columns[2]);
      }
      break;
    }
    return names.toList()..sort();
  }

  /// Name of the zone the operating system currently uses.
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
      // Try the next method.
    }
    try {
      final name = File('/etc/timezone').readAsStringSync().trim();
      if (find(name) != null) return name;
    } on FileSystemException {
      // Use UTC.
    }
    return 'UTC';
  }

  /// The zone to use for a name an operating system reported, which may be a
  /// zone of this database, a fixed offset such as `GMT+08:00`, or nothing.
  String zoneNamed(String? reported) {
    if (reported == null) return 'UTC';
    if (find(reported) != null) return reported;
    final offset = RegExp(r'^(?:GMT|UTC)([+-])(\d{1,2})(?::?00)?$')
        .firstMatch(reported);
    if (offset != null) {
      // Etc/GMT+5 is five hours *behind* Greenwich.
      final hours = int.parse(offset[2]!);
      if (hours == 0) return 'UTC';
      final name = 'Etc/GMT${offset[1] == '+' ? '-' : '+'}$hours';
      if (find(name) != null) return name;
    }
    return 'UTC';
  }
}
