import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

/// 已删除的项目。删除不会抹掉任何历史，随时可以恢复。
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
                    '已删除',
                    style: sans(28, color: p.ink, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text('内容和历史都还在，可以随时恢复', style: sans(13, color: p.inkSoft)),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.delete_outline_rounded,
                      title: '没有已删除的内容',
                      hint: '删除的任务和文件夹会出现在这里',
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
                                      '删除于 ${stamp(item.deletedAt!, store.zone, store.today)}'
                                      '  ·  原位置：${store.pathLabel(item.parentId)}',
                                      style: sans(12, color: p.inkFaint),
                                    ),
                                  ],
                                ),
                              ),
                              AppButton(
                                label: '恢复',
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
