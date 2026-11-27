import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/timezone.dart';
import 'data/journal.dart';
import 'data/store.dart';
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
  final path = '${dataDirectory(Platform.environment)}/journal.jsonl';

  final Journal journal;
  try {
    journal = Journal.open(path);
  } on JournalLocked {
    runApp(const _StartupError('aThinkThings is already running.'));
    return;
  } on FileSystemException catch (error) {
    runApp(_StartupError('Could not open the data file $path\n$error'));
    return;
  }

  final zones = ZoneDatabase();
  final store = Store(
    sink: journal,
    history: journal.events,
    zones: zones,
    systemZoneName: zones.systemZoneName(),
  );
  runApp(
    AThinkThingsApp(
      store: store,
      warning: journal.damagedLines == 0
          ? null
          : 'Unreadable lines skipped in the data file: ${journal.damagedLines}. They are still in $path.',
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
