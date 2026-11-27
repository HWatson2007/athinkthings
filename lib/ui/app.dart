import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import '../data/store.dart';
import 'app_state.dart';
import 'detail_panel.dart';
import 'directory_view.dart';
import 'schedule_view.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'trash_view.dart';
import 'widgets.dart';

class AThinkThingsApp extends StatefulWidget {
  const AThinkThingsApp({super.key, required this.store, this.warning});

  final Store store;

  /// A problem to report at startup.
  final String? warning;

  @override
  State<AThinkThingsApp> createState() => _AThinkThingsAppState();
}

class _AThinkThingsAppState extends State<AThinkThingsApp> {
  late final _ui = UiState(widget.store);
  late final _changes = Listenable.merge([widget.store, _ui]);
  late final AppLifecycleListener _lifecycle;
  late final Timer _ticker;
  int _minute = -1;
  bool _exitRefused = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExit);
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      final minute = widget.store.now.millisecondsSinceEpoch ~/ 60000;
      if (minute != _minute) {
        _minute = minute;
        _ui.tick();
      }
    });
  }

  /// Saves pending edits before the window closes. A failed write blocks it once.
  Future<AppExitResponse> _onExit() async {
    if (_ui.drafts.flush() || _exitRefused) return AppExitResponse.exit;
    _exitRefused = true;
    return AppExitResponse.cancel;
  }

  @override
  void dispose() {
    _ticker.cancel();
    _lifecycle.dispose();
    _ui.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    store: widget.store,
    ui: _ui,
    changes: _changes,
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => MaterialApp(
        title: 'aThinkThings',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: switch (widget.store.theme) {
          ThemeSetting.system => ThemeMode.system,
          ThemeSetting.light => ThemeMode.light,
          ThemeSetting.dark => ThemeMode.dark,
        },
        home: _Shell(warning: widget.warning),
      ),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({this.warning});

  final String? warning;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late String? _warning = widget.warning;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final selected = store.item(ui.selectedId);
    final detail = selected != null && store.isVisible(selected)
        ? selected
        : null;

    // Single-key shortcuts would steal keys from text fields, so all use a modifier.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            ui.showView(MainView.schedule),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            ui.showView(MainView.directory),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          ui.showView(MainView.directory);
          ui.startAdding(
            ItemKind.task,
            selected?.isFolder == true ? selected!.id : selected?.parentId,
          );
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
            ui.showDate(ui.date.addDays(-1)),
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () =>
            ui.showDate(ui.date.addDays(1)),
        const SingleActivator(LogicalKeyboardKey.keyT, alt: true): () =>
            ui.showDate(store.today),
        const SingleActivator(LogicalKeyboardKey.escape): () => ui.select(null),
      },
      // Unfocused fields hand focus to this scope; it sits inside the shortcuts, so they keep working.
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: Column(
            children: [
              if (store.error != null)
                _Banner(message: store.error!, onClose: store.clearError),
              if (_warning != null)
                _Banner(
                  message: _warning!,
                  onClose: () => setState(() => _warning = null),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Sidebar(),
                    Expanded(
                      child: switch (ui.view) {
                        MainView.schedule => const ScheduleView(),
                        MainView.directory => const DirectoryView(),
                        MainView.trash => const TrashView(),
                      },
                    ),
                    if (detail != null) DetailPanel(item: detail),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      color: p.removedSoft,
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 17, color: p.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: sans(13, color: p.ink)),
          ),
          IconAction(
            icon: Icons.close_rounded,
            tooltip: 'Dismiss',
            onTap: onClose,
          ),
        ],
      ),
    );
  }
}
