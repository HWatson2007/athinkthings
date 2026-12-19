import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../data/sync.dart';
import 'app_state.dart';
import 'format.dart';
import 'glass.dart';
import 'theme.dart';
import 'widgets.dart';

typedef _Summary = ({
  IconData icon,
  String title,
  String? detail,
  bool problem,
});

/// What to say about the state of syncing, in a word and a line.
_Summary _summary(SyncService sync, Store store) {
  final waiting = sync.pending == 0 ? null : '${sync.pending} waiting';
  switch (sync.phase) {
    case SyncPhase.off:
      return (
        icon: Icons.cloud_outlined,
        title: 'Sync',
        detail: 'Not set up',
        problem: false,
      );
    case SyncPhase.syncing:
      return (
        icon: Icons.cloud_sync_outlined,
        title: 'Syncing…',
        detail: waiting,
        problem: false,
      );
    case SyncPhase.failed:
      return (
        icon: Icons.cloud_off_outlined,
        title: 'Not synced',
        detail: sync.error ?? waiting,
        problem: true,
      );
    case SyncPhase.idle:
      final at = sync.lastSynced;
      final wall = at == null ? null : store.zone.toWall(at.toUtc());
      final time = wall == null
          ? 'Waiting'
          : clock(wall.hour * 60 + wall.minute);
      return (
        icon: Icons.cloud_done_outlined,
        title: 'Synced',
        detail: waiting == null ? time : '$time · $waiting',
        problem: false,
      );
  }
}

/// The capsule in the sidebar: whether this device is in step with the server.
class SyncButton extends StatelessWidget {
  const SyncButton({super.key, required this.sync});

  final SyncService sync;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) {
      final p = context.palette;
      final summary = _summary(sync, AppScope.of(context).store);
      return Tooltip(
        message: summary.detail == null
            ? summary.title
            : '${summary.title}: ${summary.detail}',
        child: Hoverable(
          onTap: () => showSyncDialog(context, sync),
          builder: (context, hovered) => Glass(
            color: hovered ? p.glassHover : p.glass,
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(
                  summary.icon,
                  size: 21,
                  color: summary.problem ? p.danger : p.inkSoft,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(
                          FontSize.label,
                          color: p.ink,
                          weight: FontWeight.w500,
                        ),
                      ),
                      if (summary.detail != null)
                        Text(
                          summary.detail!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(
                            13,
                            color: summary.problem ? p.danger : p.inkFaint,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showSyncDialog(BuildContext context, SyncService sync) =>
    showGlassDialog<void>(context, width: 540, child: _SyncDialog(sync: sync));

class _SyncDialog extends StatefulWidget {
  const _SyncDialog({required this.sync});

  final SyncService sync;

  @override
  State<_SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<_SyncDialog> {
  late final _address = TextEditingController(
    text: widget.sync.config?.url.toString() ?? '',
  );
  late final _token = TextEditingController(
    text: widget.sync.config?.token ?? '',
  );
  bool _hidden = true;
  bool _busy = false;

  /// What is wrong with what was typed.
  String? _problem;

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.sync.configure(_address.text, _token.text);
    } on SyncError catch (error) {
      _problem = error.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    // A server that does not answer or accept the token stays on screen, with
    // what it said, so that it can be corrected.
    if (_problem == null && widget.sync.error == null) {
      showToast(context, 'Sync is on');
      Navigator.pop(context);
    }
  }

  void _turnOff() {
    widget.sync.turnOff();
    showToast(context, 'Sync is off. The data on this device is unchanged.');
    Navigator.pop(context);
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(
      text,
      style: sans(
        FontSize.caption,
        color: context.palette.inkSoft,
        weight: FontWeight.w600,
      ),
    ),
  );

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    bool obscure = false,
    Widget? trailing,
  }) {
    final p = context.palette;
    return Glass(
      color: p.glassHover,
      height: 56,
      padding: EdgeInsets.only(left: 22, right: trailing == null ? 22 : 10),
      child: Row(
        children: [
          Icon(icon, size: 21, color: p.inkFaint),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              onTapOutside: dropFocus,
              key: key,
              controller: controller,
              obscureText: obscure,
              enableSuggestions: false,
              autocorrect: false,
              style: sans(FontSize.body, color: p.ink),
              decoration: bareInput(context, hint: hint),
              onSubmitted: (_) => _save(),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sync = widget.sync;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
      child: ListenableBuilder(
        listenable: sync,
        builder: (context, _) {
          final summary = _summary(sync, AppScope.of(context).store);
          final configured = sync.config != null;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sync',
                style: sans(
                  FontSize.heading,
                  color: p.ink,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Keeps your data in step between your devices through a server '
                'you run. Without it, everything stays on this device.',
                style: sans(FontSize.label, color: p.inkSoft),
              ),
              const SizedBox(height: 22),
              _label('Server address'),
              _field(
                key: const ValueKey('sync-address'),
                controller: _address,
                icon: Icons.link_rounded,
                hint: 'https://athinkthings.your-name.workers.dev',
              ),
              const SizedBox(height: 16),
              _label('Token'),
              _field(
                key: const ValueKey('sync-token'),
                controller: _token,
                icon: Icons.key_outlined,
                hint: 'The same on every device',
                obscure: _hidden,
                trailing: IconAction(
                  icon: _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  tooltip: _hidden ? 'Show the token' : 'Hide the token',
                  onTap: () => setState(() => _hidden = !_hidden),
                ),
              ),
              const SizedBox(height: 18),
              if (_busy)
                Text(
                  'Connecting…',
                  style: sans(FontSize.label, color: p.inkSoft),
                )
              else if (_problem != null)
                Text(
                  _problem!,
                  key: const ValueKey('sync-problem'),
                  style: sans(FontSize.label, color: p.danger),
                )
              else if (configured)
                Row(
                  children: [
                    Icon(
                      summary.icon,
                      size: 20,
                      color: summary.problem ? p.danger : p.inkSoft,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        [summary.title, ?summary.detail].join(' · '),
                        style: sans(
                          FontSize.label,
                          color: summary.problem ? p.danger : p.inkSoft,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              Row(
                children: [
                  if (configured)
                    AppButton(
                      label: 'Turn off',
                      tone: ButtonTone.danger,
                      onTap: _turnOff,
                    ),
                  const Spacer(),
                  if (configured) ...[
                    AppButton(
                      label: 'Sync now',
                      icon: Icons.sync_rounded,
                      onTap: sync.syncNow,
                    ),
                    const SizedBox(width: 10),
                  ],
                  AppButton(
                    label: configured ? 'Save' : 'Turn on',
                    tone: ButtonTone.primary,
                    onTap: _save,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
