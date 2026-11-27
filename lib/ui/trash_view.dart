import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'format.dart';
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

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 36, 32, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trash',
                    style: sans(28, color: p.ink, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Contents and history are kept. Restore any time.',
                    style: sans(13, color: p.inkSoft),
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
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: p.line),
                      itemBuilder: (context, i) {
                        final item = items[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                item.isFolder
                                    ? Icons.folder_outlined
                                    : Icons.check_circle_outline_rounded,
                                size: 18,
                                color: p.inkFaint,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: sans(14, color: p.ink),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Deleted ${stamp(item.deletedAt!, store.zone, store.today, inline: true)}'
                                      '  ·  from ${store.pathLabel(item.parentId)}',
                                      style: sans(12, color: p.inkFaint),
                                    ),
                                  ],
                                ),
                              ),
                              AppButton(
                                label: 'Restore',
                                icon: Icons.restore_rounded,
                                onTap: () => store.restore(item.id),
                              ),
                            ],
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
