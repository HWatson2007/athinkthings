import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/timezone.dart';
import 'core/zone_archive.dart';
import 'data/open_data.dart';
import 'data/store.dart';
import 'data/sync.dart';
import 'host.dart';
import 'ui/app.dart';
import 'ui/fonts.dart';
import 'ui/liquid.dart';
import 'ui/glass.dart';
import 'ui/theme.dart';

/// Data directory following XDG; `ATHINKTHINGS_DATA_DIR` overrides it.
String dataDirectory(Map<String, String> environment) {
  final custom = environment['ATHINKTHINGS_DATA_DIR'];
  if (custom != null && custom.isNotEmpty) return custom;
  final xdg = environment['XDG_DATA_HOME'];
  if (xdg != null && xdg.startsWith('/')) return '$xdg/athinkthings';
  return '${environment['HOME']}/.local/share/athinkthings';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadUiFonts();

  // Android has neither XDG folders nor a zoneinfo directory.
  const host = AndroidHost();
  final android = Platform.isAndroid;
  if (android) await prepareLiquidGlass();
  final String directory;
  final ZoneDatabase zones;
  final String zoneName;
  try {
    if (android) {
      directory = await host.dataDirectory();
      final rules = await rootBundle.load('assets/zoneinfo.bin');
      zones = ZoneDatabase.bundled(
        ZoneArchive.parse(
          rules.buffer.asUint8List(rules.offsetInBytes, rules.lengthInBytes),
        ),
      );
      zoneName = zones.zoneNamed(await host.timeZone());
    } else {
      directory = dataDirectory(Platform.environment);
      zones = ZoneDatabase();
      zoneName = zones.systemZoneName();
    }
  } on Exception catch (error) {
    runApp(_StartupError('Could not start.\n$error'));
    return;
  }

  final OpenData data;
  final Store store;
  try {
    data = OpenData.open(directory);
    store = Store(
      storage: data.storage,
      zones: zones,
      systemZoneName: zoneName,
    );
  } on DataLocked {
    runApp(const _StartupError('aThinkThings is already running.'));
    return;
  } on Exception catch (error) {
    runApp(_StartupError('Could not open the data in $directory\n$error'));
    return;
  }

  final sync = SyncService(store: store, storage: data.storage)..start();
  runApp(
    AThinkThingsApp(
      store: store,
      warning: data.notice,
      sync: sync,
      // A phone travels with its owner while the app stays in memory.
      readSystemZone: android
          ? () async => zones.zoneNamed(await host.timeZone())
          : null,
    ),
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    home: Backdrop(
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: sans(FontSize.title),
            ),
          ),
        ),
      ),
    ),
  );
}
