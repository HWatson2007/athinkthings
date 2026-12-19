import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

/// Deleted items. Deleting erases no history; items can be restored at any time.
class TrashView extends StatelessWidget {
  const TrashView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    final p = context.palette;
    final items = store.deletedItems;
    final margin = isCompact(context) ? 16.0 : 28.0;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(margin, 34, margin, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trash',
                    style: sans(
                      FontSize.page,
                      color: p.ink,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Contents and history are kept. Restore any time.',
                    style: sans(FontSize.label, color: p.inkSoft),
                  ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.delete_outline_rounded,
                      title: 'Trash is empty',
                      hint: 'Deleted tasks and folders appear here',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        margin,
                        0,
                        margin,
                        24 + barClearance(context),
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final item = items[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Glass(
                            constraints: const BoxConstraints(minHeight: 70),
                            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                            child: Row(
                              children: [
                                Glass(
                                  shape: const CircleBorder(),
                                  color: p.toggle,
                                  width: 44,
                                  height: 44,
                                  child: Icon(
                                    item.isFolder
                                        ? Icons.folder_rounded
                                        : Icons.check_rounded,
                                    size: 22,
                                    color: p.inkSoft,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: sans(
                                          FontSize.title,
                                          color: p.ink,
                                          weight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        'Deleted ${stamp(item.deletedAt!, store.zone, store.today, inline: true)}'
                                        '  ·  from ${store.pathLabel(item.parentId)}',
                                        style: sans(
                                          FontSize.caption,
                                          color: p.inkFaint,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                AppButton(
                                  label: 'Restore',
                                  icon: Icons.restore_rounded,
                                  height: 46,
                                  onTap: () => store.restore(item.id),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
