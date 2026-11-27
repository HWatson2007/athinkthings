import 'dart:io';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/core/line_diff.dart';
import 'package:athinkthings/core/time_input.dart';
import 'package:athinkthings/core/timezone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final zones = ZoneDatabase();

  group('时区', () {
    test('偏移量与系统 date 命令一致（全部可选时区，含 2037 年之后）', () {
      final instants = <int>[];
      // 1971 到 2060 年，约每 11 天取一个时刻，错开时分以覆盖跳变两侧。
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

    test('墙上时间换算成时刻', () {
      final la = zones.find('America/Los_Angeles')!;
      final shanghai = zones.find('Asia/Shanghai')!;
      expect(
        shanghai.instantOf(CivilDate(2026, 11, 27), 9 * 60),
        DateTime.utc(2026, 11, 27, 1),
      );
      // 春季跳过的 02:30 顺延为 03:30。
      expect(
        la.instantOf(CivilDate(2026, 3, 8), 150),
        DateTime.utc(2026, 3, 8, 10, 30),
      );
      // 秋季重复的 01:30 取较早的一次（夏令时）。
      expect(
        la.instantOf(CivilDate(2026, 11, 1), 90),
        DateTime.utc(2026, 11, 1, 8, 30),
      );
    });

    test('拒绝越界的时区名称', () {
      expect(zones.find('../../etc/passwd'), isNull);
      expect(zones.find('/etc/localtime'), isNull);
      expect(zones.find('Nowhere/City'), isNull);
    });
  });

  test('日期运算', () {
    expect(CivilDate(2026, 11, 31), CivilDate(2026, 12, 1));
    expect(CivilDate(2026, 1, 31).addMonths(1), CivilDate(2026, 2, 28));
    expect(CivilDate(2026, 12, 31).addDays(1).toString(), '2027-01-01');
    expect(CivilDate.tryParse('2026-02-30'), isNull);
  });

  test('时间输入', () {
    expect(parseTimeOfDay('9'), 540);
    expect(parseTimeOfDay('930'), 570);
    expect(parseTimeOfDay('09：30'), 570);
    expect(parseTimeOfDay('24:00'), isNull);
    expect(parseTimeOfDay('abc'), isNull);
  });

  test('快速添加', () {
    expect(parseQuickAdd('9:30 晨会'), (minutes: 570, title: '晨会'));
    expect(parseQuickAdd('14：00复盘'), (minutes: 840, title: '复盘'));
    expect(parseQuickAdd('2026 年计划'), (minutes: null, title: '2026 年计划'));
    expect(parseQuickAdd('99:99 乱写'), (minutes: null, title: '99:99 乱写'));
    expect(parseQuickAdd('1:100 模型'), (minutes: null, title: '1:100 模型'));
  });

  test('按行比较', () {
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
