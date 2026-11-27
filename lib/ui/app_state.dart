/// 界面状态（当前视图、选中项等），不写入操作日志。
library;

import 'package:flutter/widgets.dart';

import '../core/civil_date.dart';
import '../data/item.dart';
import '../data/store.dart';

enum MainView { schedule, directory, trash }

/// 正在编辑、尚未保存的内容。离开当前界面前要先写入。
class Drafts {
  final _pending = <bool Function()>{};

  void add(bool Function() flush) => _pending.add(flush);

  void remove(bool Function() flush) => _pending.remove(flush);

  /// 全部写入；任何一项失败则返回 false。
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

  /// 目录里被折叠的文件夹。
  final collapsed = <String>{};

  MainView view = MainView.schedule;

  /// null 表示跟随“今天”。
  CivilDate? _date;
  CivilDate? _month;

  String? selectedId;
  String? renamingId;

  /// 目录里正在输入的新项目。
  ({ItemKind kind, String? parentId})? adding;

  CivilDate get date => _date ?? store.today;

  /// 小日历显示的月份。
  CivilDate get month => _month ?? CivilDate(date.year, date.month, 1);

  void showDate(CivilDate date) {
    if (!drafts.flush()) return;
    _date = date == store.today ? null : date;
    _month = null;
    view = MainView.schedule;
    selectedId = null;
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

  /// 在目录中定位一个项目。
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

  /// 时间流逝后刷新界面（“现在”指示线、跨过零点）。
  void tick() => notifyListeners();
}

class AppScope extends InheritedNotifier<Listenable> {
  const AppScope({
    super.key,
    required this.store,
    required this.ui,
    required Listenable changes,
    required super.child,
  }) : super(notifier: changes);

  final Store store;
  final UiState ui;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}
