import 'dart:io';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/core/line_diff.dart';
import 'package:athinkthings/core/time_input.dart';
import 'package:athinkthings/core/timezone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final zones = ZoneDatabase();

  group('time zones', () {
    test('offsets match the system date command (all zones, past 2037)', () {
      final instants = <int>[];
      // An instant about every 11 days from 1971 to 2060, at drifting times of day.
      for (
        var t = DateTime.utc(1971).millisecondsSinceEpoch ~/ 1000;
        t < DateTime.utc(2060).millisecondsSinceEpoch ~/ 1000;
        t += 11 * 86400 + 3571
      ) {
        instants.add(t);
      }
      final input = File('${Directory.systemTemp.path}/att_instants_$pid')
        ..writeAsStringSync(instants.map((t) => '@$t').join('\n'));
      addTearDown(input.deleteSync);

      final mismatches = <String>[];
      for (final name in zones.names) {
        final zone = zones.find(name);
        expect(zone, isNotNull, reason: name);
        final output = Process.runSync(
          'date',
          ['-f', input.path, '+%::z'],
          environment: {'TZ': name},
        );
        final expected = (output.stdout as String).trim().split('\n');
        expect(expected, hasLength(instants.length), reason: name);
        for (var i = 0; i < instants.length; i++) {
          final sign = expected[i].startsWith('-') ? -1 : 1;
          final [h, m, s] = expected[i]
              .substring(1)
              .split(':')
              .map(int.parse)
              .toList();
          final want = sign * (h * 3600 + m * 60 + s);
          final got = zone!
              .offsetAt(
                DateTime.fromMillisecondsSinceEpoch(
                  instants[i] * 1000,
                  isUtc: true,
                ),
              )
              .inSeconds;
          if (got != want) {
            mismatches.add('$name @${instants[i]} want $want got $got');
            break;
          }
        }
      }
      expect(mismatches, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('wall-clock time to instant', () {
      final la = zones.find('America/Los_Angeles')!;
      final shanghai = zones.find('Asia/Shanghai')!;
      expect(
        shanghai.instantOf(CivilDate(2026, 11, 27), 9 * 60),
        DateTime.utc(2026, 11, 27, 1),
      );
      // Spring forward: the skipped 02:30 becomes 03:30.
      expect(
        la.instantOf(CivilDate(2026, 3, 8), 150),
        DateTime.utc(2026, 3, 8, 10, 30),
      );
      // Fall back: the repeated 01:30 resolves to the earlier (daylight) one.
      expect(
        la.instantOf(CivilDate(2026, 11, 1), 90),
        DateTime.utc(2026, 11, 1, 8, 30),
      );
    });

    test('rejects names outside the database', () {
      expect(zones.find('../../etc/passwd'), isNull);
      expect(zones.find('/etc/localtime'), isNull);
      expect(zones.find('Nowhere/City'), isNull);
    });
  });

  test('date arithmetic', () {
    expect(CivilDate(2026, 11, 31), CivilDate(2026, 12, 1));
    expect(CivilDate(2026, 1, 31).addMonths(1), CivilDate(2026, 2, 28));
    expect(CivilDate(2026, 12, 31).addDays(1).toString(), '2027-01-01');
    expect(CivilDate.tryParse('2026-02-30'), isNull);
  });

  test('time input', () {
    expect(parseTimeOfDay('9'), 540);
    expect(parseTimeOfDay('930'), 570);
    expect(parseTimeOfDay('09\uFF1A30'), 570);
    expect(parseTimeOfDay('24:00'), isNull);
    expect(parseTimeOfDay('abc'), isNull);
  });

  test('quick add', () {
    expect(parseQuickAdd('9:30 Standup'), (minutes: 570, title: 'Standup'));
    expect(parseQuickAdd('14\uFF1A00Review'), (minutes: 840, title: 'Review'));
    expect(parseQuickAdd('2026 plans'), (minutes: null, title: '2026 plans'));
    expect(parseQuickAdd('99:99 junk'), (minutes: null, title: '99:99 junk'));
    expect(parseQuickAdd('1:100 model'), (minutes: null, title: '1:100 model'));
  });

  test('line diff', () {
    expect(diffLines('a\nb\nc', 'a\nx\nc\nd'), const [
      DiffLine(DiffKind.same, 'a'),
      DiffLine(DiffKind.removed, 'b'),
      DiffLine(DiffKind.added, 'x'),
      DiffLine(DiffKind.same, 'c'),
      DiffLine(DiffKind.added, 'd'),
    ]);
    expect(diffLines('', 'a'), const [DiffLine(DiffKind.added, 'a')]);
    expect(diffLines('a', ''), const [DiffLine(DiffKind.removed, 'a')]);
  });
}
