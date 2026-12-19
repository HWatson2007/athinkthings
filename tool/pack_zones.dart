/// Packs a zoneinfo directory into the archive the app ships for Android.
///
///     dart run tool/pack_zones.dart [zoneinfo directory] [output file]
///
/// Run it again, and ship a new release, to bring the rules up to date.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:athinkthings/core/zone_archive.dart';

final _validName = RegExp(r'^[A-Za-z0-9_+\-]+(/[A-Za-z0-9_+\-]+)*$');

/// Directories that repeat the zones, and files that are not zones.
const _skipped = {'posix', 'right', 'localtime', 'posixrules', 'Factory'};

void main(List<String> arguments) {
  final root = Directory(
    arguments.isNotEmpty ? arguments[0] : '/usr/share/zoneinfo',
  );
  final output = File(
    arguments.length > 1 ? arguments[1] : 'assets/zoneinfo.bin',
  );

  final files = <String, Uint8List>{};
  for (final entity in root.listSync(recursive: true, followLinks: true)) {
    if (entity is! File) continue;
    final name = entity.path.substring(root.path.length + 1);
    if (name.split('/').any(_skipped.contains)) continue;
    final bytes = entity.readAsBytesSync();
    final isZone =
        _validName.hasMatch(name) &&
        bytes.length > 4 &&
        String.fromCharCodes(bytes, 0, 4) == 'TZif';
    // The tables are what lists the zones to choose from.
    if (isZone || name == 'zone.tab' || name == 'zone1970.tab') {
      files[name] = bytes;
    }
  }
  // Old names such as Asia/Calcutta, which a phone may still report and which
  // other devices may have recorded. Some systems keep these in a separate
  // package, so they are taken from the list of links rather than the files.
  final links = File('${root.path}/tzdata.zi');
  if (links.existsSync()) {
    for (final line in links.readAsLinesSync()) {
      final parts = line.split(' ');
      if (parts.length != 3 || parts[0] != 'L') continue;
      final (target, name) = (parts[1], parts[2]);
      if (_validName.hasMatch(name) && !files.containsKey(name)) {
        final content = files[target];
        if (content != null) files[name] = content;
      }
    }
  }
  if (!files.containsKey('UTC') || !files.containsKey('Asia/Shanghai')) {
    stderr.writeln('${root.path} does not look like a zoneinfo directory.');
    exit(1);
  }

  final archive = ZoneArchive.pack(files);
  output
    ..createSync(recursive: true)
    ..writeAsBytesSync(archive);
  final version = File('${root.path}/tzdata.zi').existsSync()
      ? File('${root.path}/tzdata.zi').readAsLinesSync().first
      : 'unknown version';
  stdout.writeln(
    '${files.length} files, ${archive.length} bytes in ${output.path} ($version)',
  );
}
