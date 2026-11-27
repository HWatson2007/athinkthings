import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/timezone.dart';
import 'data/journal.dart';
import 'data/store.dart';
import 'ui/app.dart';
import 'ui/fonts.dart';
import 'ui/theme.dart';

/// 数据目录，遵循 XDG 规范；`ATHINKTHINGS_DATA_DIR` 可覆盖。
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
    runApp(const _StartupError('aThinkThings 已经在运行。'));
    return;
  } on FileSystemException catch (error) {
    runApp(_StartupError('无法打开数据文件 $path\n$error'));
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
          : '数据文件中有 ${journal.damagedLines} 行无法读取，已跳过（原内容仍保留在 $path）。',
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
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(message, textAlign: TextAlign.center, style: sans(15)),
        ),
      ),
    ),
  );
}
