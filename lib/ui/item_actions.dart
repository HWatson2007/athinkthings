/// Actions shared by the directory, the trash and the detail panel.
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

/// Deleting can be undone, so there is no confirmation dialog.
void deleteItem(BuildContext context, Item item) {
  final scope = AppScope.of(context);
  final store = scope.store;
  if (!scope.ui.drafts.flush()) return;
  if (scope.ui.selectedId == item.id) scope.ui.select(null);
  if (!store.delete(item.id)) return;
  showToast(
    context,
    'Deleted “${item.title}”',
    onUndo: () => store.restore(item.id),
  );
}

/// Brings a deleted item back, after keeping what was just typed for it.
void restoreItem(BuildContext context, Item item) {
  final scope = AppScope.of(context);
  if (!scope.ui.drafts.flush()) return;
  scope.store.restore(item.id);
}
