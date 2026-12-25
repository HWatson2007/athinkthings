/// How dates, times and time zones are shown.
library;

import '../core/civil_date.dart';
import '../core/timezone.dart';

/// Monday first.
const weekdayShort = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String weekdayName(CivilDate date) => _weekdays[date.weekday - 1];

String monthName(CivilDate date) => _months[date.month - 1];

/// `Nov 3`
String _monthDay(CivilDate date) =>
    '${monthName(date).substring(0, 3)} ${date.day}';

String _two(int n) => n.toString().padLeft(2, '0');

String clock(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

/// The time of day of [instant] in [zone]: `14:03`.
String clockAt(DateTime instant, Zone zone) {
  final wall = zone.toWall(instant);
  return clock(wall.hour * 60 + wall.minute);
}

/// A length of time: `1h 05m`, `35m`, `40s`. Without [seconds], less than a
/// minute is `0m`.
String span(Duration length, {bool seconds = true}) {
  if (length.inMinutes == 0) {
    return seconds && length.inSeconds > 0 ? '${length.inSeconds}s' : '0m';
  }
  final minutes = length.inMinutes;
  return minutes < 60
      ? '${minutes}m'
      : '${minutes ~/ 60}h ${_two(minutes % 60)}m';
}

/// As a running timer shows it: `0:05:09`.
String stopwatch(Duration length) =>
    '${length.inHours}:${_two(length.inMinutes % 60)}:'
    '${_two(length.inSeconds % 60)}';

/// `1 folder`, `2 folders`.
String plural(int count, String noun) => '$count $noun${count == 1 ? '' : 's'}';

String? relativeDay(CivilDate date, CivilDate today) =>
    switch (date.differenceInDays(today)) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ => null,
    };

/// `Today`, `Nov 3`, `Nov 3, 2025`.
String shortDate(CivilDate date, CivilDate today) =>
    relativeDay(date, today) ??
    (date.year == today.year
        ? _monthDay(date)
        : '${_monthDay(date)}, ${date.year}');

/// `Friday, Nov 27`; the year is added when it is not the current one.
String longDate(CivilDate date, CivilDate today) =>
    '${weekdayName(date)}, ${_monthDay(date)}'
    '${date.year == today.year ? '' : ', ${date.year}'}';

/// Time of an operation: `Today 14:03`, `Nov 3, 09:00`. With [inline] the
/// relative day is lowercase so it can follow other words; with [seconds] the
/// seconds are included.
String stamp(
  DateTime instant,
  Zone zone,
  CivilDate today, {
  bool seconds = false,
  bool inline = false,
}) {
  final wall = zone.toWall(instant);
  final date = CivilDate.of(wall);
  final time =
      '${_two(wall.hour)}:${_two(wall.minute)}'
      '${seconds ? ':${_two(wall.second)}' : ''}';
  final relative = relativeDay(date, today);
  if (relative == null) return '${shortDate(date, today)}, $time';
  return '${inline ? relative.toLowerCase() : relative} $time';
}

String offsetLabel(Duration offset) {
  final minutes = offset.inMinutes.abs();
  final sign = offset.isNegative ? '−' : '+';
  return 'UTC$sign${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
}

/// A timestamp with nothing left out.
String fullStamp(DateTime instant, Zone zone) {
  final wall = zone.toWall(instant);
  return '${CivilDate.of(wall)} ${_two(wall.hour)}:${_two(wall.minute)}:'
      '${_two(wall.second)}  ${offsetLabel(zone.offsetAt(instant))}';
}

/// Widely used zones, listed first in the picker.
const commonZones = [
  'Asia/Shanghai',
  'Asia/Hong_Kong',
  'Asia/Taipei',
  'Asia/Tokyo',
  'Asia/Seoul',
  'Asia/Singapore',
  'Asia/Bangkok',
  'Asia/Kolkata',
  'Asia/Dubai',
  'Europe/Moscow',
  'Europe/Istanbul',
  'Europe/London',
  'Europe/Paris',
  'Europe/Berlin',
  'Africa/Cairo',
  'Africa/Johannesburg',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Toronto',
  'America/Sao_Paulo',
  'Pacific/Honolulu',
  'Pacific/Auckland',
  'Australia/Sydney',
  'UTC',
];

/// Cities that share a zone named after somewhere else.
const _otherCities = {
  'Asia/Shanghai': 'Beijing',
  'Asia/Kolkata': 'Delhi, Mumbai',
  'Asia/Ho_Chi_Minh': 'Saigon',
  'America/Los_Angeles': 'San Francisco',
};

/// The city a zone is named after: `America/New_York` is `New York`.
String zoneCity(String name) => name.split('/').last.replaceAll('_', ' ');

/// [zoneCity] plus other well-known cities in the same zone.
String zoneLabel(String name) {
  final others = _otherCities[name];
  return others == null ? zoneCity(name) : '${zoneCity(name)} · $others';
}

/// Whether a search [query] matches a zone, by identifier or city.
bool zoneMatches(String name, String query) {
  final wanted = query.trim().toLowerCase();
  return name.toLowerCase().contains(wanted.replaceAll(' ', '_')) ||
      zoneLabel(name).toLowerCase().contains(wanted);
}
