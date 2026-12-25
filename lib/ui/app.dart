import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import '../data/store.dart';
import '../data/sync.dart';
import 'app_state.dart';
import 'detail_panel.dart';
import 'directory_view.dart';
import 'glass.dart';
import 'liquid.dart';
import 'more_view.dart';
import 'record_panel.dart';
import 'schedule_view.dart';
import 'side_panel.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'time_view.dart';
import 'timer.dart';
import 'trash_view.dart';
import 'widgets.dart';

class AThinkThingsApp extends StatefulWidget {
  const AThinkThingsApp({
    super.key,
    required this.store,
    this.warning,
    this.sync,
    this.readSystemZone,
  });

  final Store store;

  /// Asks the system which zone it is set to now; null where the zone is read
  /// once at startup.
  final Future<String> Function()? readSystemZone;

  /// Keeps the data in step with other devices; null where that is not offered.
  final SyncService? sync;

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
    _lifecycle = AppLifecycleListener(
      onExitRequested: _onExit,
      onResume: _onResume,
      // A phone may end the app while it is out of sight, with no further
      // notice. On a desktop, windows lose focus while text is half typed, which
      // must not be saved as it is.
      onHide: touchScreen ? _onHide : null,
    );
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      final minute = widget.store.now.millisecondsSinceEpoch ~/ 60000;
      if (minute != _minute) {
        _minute = minute;
        _ui.tick();
      }
    });
  }

  void _onResume() {
    // Others may have made changes while this was out of sight.
    widget.sync?.syncNow();
    widget.readSystemZone?.call().then(widget.store.followSystemZone);
  }

  void _onHide() {
    _ui.drafts.flush();
    widget.sync?.syncNow();
  }

  /// Saves pending edits before the window closes, and sends them if it can
  /// without a long wait. A failed write blocks closing once.
  Future<AppExitResponse> _onExit() async {
    if (!_ui.drafts.flush() && !_exitRefused) {
      _exitRefused = true;
      return AppExitResponse.cancel;
    }
    await widget.sync?.syncNow().timeout(
      const Duration(seconds: 3),
      onTimeout: () {},
    );
    return AppExitResponse.exit;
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
    sync: widget.sync,
    changes: _changes,
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => MaterialApp(
        title: 'aThinkThings',
        debugShowCheckedModeBanner: false,
        builder: (context, child) =>
            LetGoWithKeyboard(child: LiquidHost(child: child!)),
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: switch (widget.store.theme) {
          ThemeSetting.system => ThemeMode.system,
          ThemeSetting.light => ThemeMode.light,
          ThemeSetting.dark => ThemeMode.dark,
        },
        home: Backdrop(child: _Shell(warning: widget.warning)),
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
  final _scaffold = GlobalKey<ScaffoldState>();
  late String? _warning = widget.warning;
  bool _drawerOpen = false;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final store = scope.store;
    final ui = scope.ui;
    final item = store.item(ui.selectedId);
    final selected = item != null && store.isVisible(item) ? item : null;
    // In the trash something deleted is opened too, to be read and added to.
    final trash = ui.view == MainView.trash;
    final detail = trash ? item : selected;
    final record = store.record(ui.selectedId);
    final timed = record != null && (trash || record.deletedAt == null)
        ? record
        : null;
    final open = detail != null || timed != null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bars = dark ? Brightness.light : Brightness.dark;

    // Single-key shortcuts would steal keys from text fields, so all use a modifier.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            ui.showView(MainView.schedule),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            ui.showView(MainView.directory),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true):
            ui.showTime,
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            // One column and a bar at the bottom, as on a phone held upright.
            final phone = constraints.maxWidth < 600;
            // Too narrow for three columns: the details float over the list.
            final floating = constraints.maxWidth < 1180;
            final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
            final inset = MediaQuery.paddingOf(context).bottom;
            // Android's Directory scrolls under the status bar too, where it
            // is blurred. Not with something else at the top.
            final underStatus =
                phone &&
                touchScreen &&
                ui.view == MainView.directory &&
                !open &&
                store.error == null &&
                _warning == null;

            final view = switch (ui.view) {
              MainView.schedule => const ScheduleView(),
              MainView.directory => const DirectoryView(),
              MainView.time => const TimeView(),
              MainView.trash => const TrashView(),
              // Turned wide, the sidebar holds what the page does.
              MainView.more => phone ? const MoreView() : const ScheduleView(),
            };

            return PopScope(
              // The back button closes the drawer, then the details, then goes
              // from the trash to the page it was opened from, then to the
              // schedule, and only then leaves the app. The drawer has to be
              // named here: left to itself, Android takes Back for "leave".
              canPop:
                  !phone ||
                  (!_drawerOpen && !open && ui.view == MainView.schedule),
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                if (_drawerOpen) {
                  _scaffold.currentState?.closeDrawer();
                } else if (open) {
                  ui.select(null);
                } else if (ui.view == MainView.trash && touchScreen) {
                  ui.showView(MainView.more);
                } else {
                  ui.showView(MainView.schedule);
                }
              },
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarContrastEnforced: false,
                  statusBarIconBrightness: bars,
                  systemNavigationBarIconBrightness: bars,
                ),
                child: Scaffold(
                  key: _scaffold,
                  onDrawerChanged: (open) => setState(() => _drawerOpen = open),
                  // An Android phone has the More page instead.
                  drawer: phone && !touchScreen
                      ? Drawer(
                          width: 300,
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          shape: const RoundedRectangleBorder(),
                          child: SafeArea(
                            child: Sidebar(
                              floating: true,
                              onNavigate: () =>
                                  _scaffold.currentState?.closeDrawer(),
                            ),
                          ),
                        )
                      : null,
                  body: SafeArea(
                    top: !underStatus,
                    // A phone's pages scroll under the system's bar at the
                    // bottom, as under its own bar; the bar floating over them
                    // keeps clear of it.
                    bottom: !phone,
                    child: Column(
                      children: [
                        if (store.error != null)
                          _Banner(
                            message: store.error!,
                            onClose: store.clearError,
                          ),
                        if (_warning != null)
                          _Banner(
                            message: _warning!,
                            onClose: () => setState(() => _warning = null),
                          ),
                        Expanded(
                          // Every child has a key. The bar and the frosted strip
                          // come and go (with the keyboard, say); without keys the
                          // ones after them would take over each other's place
                          // and be rebuilt from nothing, taking with them what is
                          // being typed in the details.
                          child: Stack(
                            children: [
                              Positioned.fill(
                                key: const ValueKey('page'),
                                right: open && !floating
                                    ? SidePanel.width + SidePanel.margin
                                    : 0,
                                child: phone
                                    // Hidden, not removed, while the details
                                    // cover it, so that its scroll position stays.
                                    ? Offstage(offstage: open, child: view)
                                    : Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          const Sidebar(),
                                          Expanded(child: view),
                                        ],
                                      ),
                              ),
                              // The system's buttons would sit on top of text that
                              // scrolls under them; a frosted strip keeps both
                              // readable.
                              if (phone && inset > 0)
                                Positioned(
                                  key: const ValueKey('frost'),
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  height: inset,
                                  child: IgnorePointer(
                                    child: ClipRect(
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: 14,
                                          sigmaY: 14,
                                        ),
                                        child: ColoredBox(
                                          color: context.palette.canvas
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              // The pages scroll under it; they leave room at their
                              // end.
                              // The timer, within reach above the bar. The Time
                              // page has it in its own place.
                              if (phone &&
                                  !open &&
                                  !keyboard &&
                                  ui.view != MainView.time)
                                Positioned(
                                  key: const ValueKey('float'),
                                  right: 16,
                                  bottom: 74 + inset,
                                  child: const FloatingTimer(),
                                ),
                              if (phone && !open && !keyboard)
                                Positioned(
                                  key: const ValueKey('phone-bar'),
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: PhoneBar(
                                    onMenu: () =>
                                        _scaffold.currentState?.openDrawer(),
                                  ),
                                ),
                              // Same key either way, so resizing the window keeps
                              // what is being typed.
                              if (open)
                                Positioned(
                                  key: const ValueKey('details'),
                                  top: 0,
                                  right: 0,
                                  bottom: phone ? inset : 0,
                                  left: phone ? 0 : null,
                                  child: detail != null
                                      ? DetailPanel(
                                          item: detail,
                                          floating: floating,
                                          fullScreen: phone,
                                        )
                                      : RecordPanel(
                                          record: timed!,
                                          floating: floating,
                                          fullScreen: phone,
                                        ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Glass(
        color: Color.alphaBlend(p.removedSoft, p.glass),
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(22, 6, 8, 6),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 21, color: p.danger),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: sans(FontSize.label, color: p.ink)),
            ),
            IconAction(
              icon: Icons.close_rounded,
              tooltip: 'Dismiss',
              onTap: onClose,
            ),
          ],
        ),
      ),
    );
  }
}
