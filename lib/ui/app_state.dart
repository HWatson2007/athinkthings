/// UI state (current view, selection and so on); not written to the journal.
library;

import 'package:flutter/widgets.dart';

import '../core/civil_date.dart';
import '../data/item.dart';
import '../data/store.dart';
import '../data/sync.dart';

/// [time] holds the time records; [more] is the page an Android phone has in
/// place of the sidebar.
enum MainView { schedule, directory, time, trash, more }

/// Edits not yet saved. They are written before leaving the current screen.
class Drafts {
  final _pending = <bool Function()>{};

  void add(bool Function() flush) => _pending.add(flush);

  void remove(bool Function() flush) => _pending.remove(flush);

  /// Writes everything; false if any write failed.
  bool flush() {
    var saved = true;
    for (final flush in _pending.toList()) {
      saved = flush() && saved;
    }
    return saved;
  }
}

class UiState extends ChangeNotifier {
  UiState(this.store);

  final Store store;
  final drafts = Drafts();

  /// Folders collapsed in the directory.
  final collapsed = <String>{};

  MainView view = MainView.schedule;

  /// null follows today.
  CivilDate? _date;
  CivilDate? _month;

  String? selectedId;
  String? renamingId;

  /// The new item being typed in the directory.
  ({ItemKind kind, String? parentId})? adding;

  CivilDate get date => _date ?? store.today;

  /// Month shown by the mini calendar.
  CivilDate get month => _month ?? CivilDate(date.year, date.month, 1);

  /// Shows [date] on the page that shows a day: the Time page if it is open,
  /// else the schedule.
  void showDate(CivilDate date) {
    if (!drafts.flush()) return;
    _date = date == store.today ? null : date;
    _month = null;
    if (view != MainView.time) view = MainView.schedule;
    selectedId = null;
    notifyListeners();
  }

  /// Opens the Time page on today.
  void showTime() {
    if (!drafts.flush()) return;
    view = MainView.time;
    _date = null;
    _month = null;
    selectedId = null;
    adding = null;
    renamingId = null;
    notifyListeners();
  }

  /// Opens a time record on the Time page: on today if it reaches into it, else
  /// on the day it started.
  void openRecord(String id) {
    final record = store.record(id);
    if (record == null || !drafts.flush()) return;
    final start = CivilDate.of(store.zone.toWall(record.start));
    final reachesToday = store.recordsOn(store.today).any((r) => r.id == id);
    view = MainView.time;
    _date = reachesToday || start == store.today ? null : start;
    _month = null;
    adding = null;
    renamingId = null;
    selectedId = id;
    notifyListeners();
  }

  void showMonth(CivilDate month) {
    _month = CivilDate(month.year, month.month, 1);
    notifyListeners();
  }

  void showView(MainView next) {
    if (view == next || !drafts.flush()) return;
    view = next;
    selectedId = null;
    adding = null;
    renamingId = null;
    notifyListeners();
  }

  void select(String? id) {
    if (selectedId == id || !drafts.flush()) return;
    selectedId = id;
    notifyListeners();
  }

  /// Locates an item in the directory.
  void reveal(String id) {
    final item = store.item(id);
    if (item == null || !drafts.flush()) return;
    view = MainView.directory;
    for (final folder in store.ancestors(item)) {
      collapsed.remove(folder.id);
    }
    selectedId = id;
    notifyListeners();
  }

  void toggleFolder(String id) {
    if (!collapsed.remove(id)) collapsed.add(id);
    notifyListeners();
  }

  void startAdding(ItemKind kind, [String? parentId]) {
    if (!drafts.flush()) return;
    view = MainView.directory;
    if (parentId != null) collapsed.remove(parentId);
    renamingId = null;
    adding = (kind: kind, parentId: parentId);
    notifyListeners();
  }

  void stopAdding() {
    if (adding == null) return;
    adding = null;
    notifyListeners();
  }

  void startRenaming(String id) {
    adding = null;
    renamingId = id;
    notifyListeners();
  }

  void stopRenaming() {
    if (renamingId == null) return;
    renamingId = null;
    notifyListeners();
  }

  /// Refreshes time-dependent UI (the now line, crossing midnight).
  void tick() => notifyListeners();
}

class AppScope extends InheritedNotifier<Listenable> {
  const AppScope({
    super.key,
    required this.store,
    required this.ui,
    required Listenable changes,
    required super.child,
    this.sync,
  }) : super(notifier: changes);

  final Store store;
  final UiState ui;

  /// Null where syncing is not offered.
  final SyncService? sync;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}
