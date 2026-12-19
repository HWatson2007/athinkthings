import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/timezone.dart';
import 'data/open_data.dart';
import 'data/store.dart';
import 'data/sync.dart';
import 'ui/app.dart';
import 'ui/fonts.dart';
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
  final directory = dataDirectory(Platform.environment);
  final zones = ZoneDatabase();

  final OpenData data;
  final Store store;
  try {
    data = OpenData.open(directory);
    store = Store(
      storage: data.storage,
      zones: zones,
      systemZoneName: zones.systemZoneName(),
    );
  } on DataLocked {
    runApp(const _StartupError('aThinkThings is already running.'));
    return;
  } on Exception catch (error) {
    runApp(_StartupError('Could not open the data in $directory\n$error'));
    return;
  }

  final sync = SyncService(store: store, storage: data.storage)..start();
  runApp(AThinkThingsApp(store: store, warning: data.notice, sync: sync));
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
