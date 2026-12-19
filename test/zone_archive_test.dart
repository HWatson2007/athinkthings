import 'dart:io';
import 'dart:typed_data';

import 'package:athinkthings/core/civil_date.dart';
import 'package:athinkthings/core/timezone.dart';
import 'package:athinkthings/core/zone_archive.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(List<int> values) => Uint8List.fromList(values);

void main() {
  group('ZoneArchive', () {
    test('gives back every file, and keeps equal ones once', () {
      final a = bytes(List.generate(300, (i) => i % 251));
      final b = bytes([1, 2, 3]);
      final packed = ZoneArchive.pack({
        'Asia/Calcutta': a,
        'Asia/Kolkata': bytes(a),
        'Etc/UTC': b,
      });
      final archive = ZoneArchive.parse(packed);

      expect(
        archive.names,
        unorderedEquals(['Asia/Calcutta', 'Asia/Kolkata', 'Etc/UTC']),
      );
      expect(archive.read('Asia/Kolkata'), a);
      expect(archive.read('Asia/Calcutta'), a);
      expect(archive.read('Etc/UTC'), b);
      expect(archive.read('Nowhere'), isNull);
      // One copy of `a`, not two.
      expect(packed.length, lessThan(8 + 3 * (1 + 20 + 8) + 300 + 3 + 1));
    });

    test('refuses what is not an archive', () {
      expect(() => ZoneArchive.parse(bytes([])), throwsFormatException);
      expect(
        () => ZoneArchive.parse(bytes(List.filled(40, 0x41))),
        throwsFormatException,
      );
      final good = ZoneArchive.pack({
        'UTC': bytes([1, 2, 3, 4]),
      });
      expect(
        () =>
            ZoneArchive.parse(Uint8List.sublistView(good, 0, good.length - 2)),
        throwsFormatException,
      );
    });
  });

  group('the zones shipped for Android', () {
    final shipped = File('assets/zoneinfo.bin');
    late ZoneDatabase bundled;

    setUpAll(() {
      bundled = ZoneDatabase.bundled(
        ZoneArchive.parse(shipped.readAsBytesSync()),
      );
    });

    test('offer the zones to choose from, all of which load', () {
      expect(
        bundled.names,
        containsAll(['UTC', 'Asia/Shanghai', 'America/New_York']),
      );
      expect(bundled.names.length, greaterThan(300));
      for (final name in bundled.names) {
        expect(bundled.find(name), isNotNull, reason: name);
      }
    });

    test('also know the old names of zones', () {
      const hour = Duration(hours: 1);
      final winter = DateTime.utc(2026, 1, 15);
      expect(bundled.find('Asia/Calcutta')!.offsetAt(winter), hour * 5.5);
      expect(bundled.find('Asia/Saigon')!.offsetAt(winter), hour * 7);
      expect(bundled.find('US/Eastern')!.offsetAt(winter), hour * -5);
    });

    test('agree with the system on summer and winter times', () {
      if (!Directory('/usr/share/zoneinfo').existsSync()) return;
      final system = ZoneDatabase();
      final instants = [
        DateTime.utc(2026, 1, 15, 12),
        DateTime.utc(2026, 7, 15, 12),
        DateTime.utc(2026, 3, 29, 1, 30),
      ];
      for (final name in [
        'UTC',
        'Asia/Shanghai',
        'Asia/Kolkata',
        'America/New_York',
        'Europe/Paris',
        'Australia/Sydney',
        'Pacific/Auckland',
      ]) {
        for (final at in instants) {
          expect(
            bundled.find(name)!.offsetAt(at),
            system.find(name)!.offsetAt(at),
            reason: '$name at $at',
          );
        }
      }
      expect(
        bundled.find('Asia/Shanghai')!.instantOf(CivilDate(2026, 5, 1), 9 * 60),
        DateTime.utc(2026, 5, 1, 1),
      );
    });
  });

  group('zoneNamed', () {
    final zones = ZoneDatabase.bundled(
      ZoneArchive.parse(File('assets/zoneinfo.bin').readAsBytesSync()),
    );

    test('keeps a name the database knows', () {
      expect(zones.zoneNamed('Asia/Shanghai'), 'Asia/Shanghai');
      expect(zones.zoneNamed('UTC'), 'UTC');
    });

    test('turns a fixed offset into the zone with that offset', () {
      // Etc/GMT-8 is eight hours *ahead* of Greenwich.
      expect(zones.zoneNamed('GMT+08:00'), 'Etc/GMT-8');
      expect(zones.zoneNamed('GMT-05:00'), 'Etc/GMT+5');
      expect(zones.zoneNamed('GMT+8'), 'Etc/GMT-8');
      expect(zones.zoneNamed('GMT+00:00'), 'UTC');
      expect(
        zones.find('Etc/GMT-8')!.offsetAt(DateTime.utc(2026)),
        const Duration(hours: 8),
      );
    });

    test('uses UTC when there is nothing to go by', () {
      expect(zones.zoneNamed(null), 'UTC');
      expect(zones.zoneNamed('Mars/Olympus'), 'UTC');
      expect(zones.zoneNamed('GMT+05:30'), 'UTC');
    });
  });
}
