/// 目录与详情面板共用的操作。
library;

import 'package:material_ui/material_ui.dart';

import '../data/item.dart';
import 'app_state.dart';
import 'pickers.dart';
import 'widgets.dart';

Future<void> moveItem(BuildContext context, Item item) async {
  final scope = AppScope.of(context);
  if (!scope.ui.drafts.flush()) return;
  final target = await pickFolder(context, scope.store, movingId: item.id);
  if (target == null) return;
  scope.store.move(item.id, target.folderId);
}

/// 删除可以撤销，所以不弹确认框。
void deleteItem(BuildContext context, Item item) {
  final scope = AppScope.of(context);
  final store = scope.store;
  if (!scope.ui.drafts.flush()) return;
  if (scope.ui.selectedId == item.id) scope.ui.select(null);
  if (!store.delete(item.id)) return;
  showToast(
    context,
    '已删除“${item.title}”',
    onUndo: () => store.restore(item.id),
  );
}
