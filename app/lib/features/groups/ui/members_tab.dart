import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../data/groups_repository.dart';
import '../domain/models.dart';

class MembersTab extends ConsumerWidget {
  const MembersTab({super.key, required this.group});

  final Group group;

  Future<void> _addGuest(BuildContext context, WidgetRef ref) async {
    final name = await showTextDialog(
      context,
      title: 'Gast hinzufügen',
      label: 'Name',
      confirm: 'Hinzufügen',
      capitalization: TextCapitalization.words,
    );
    if (name == null || !context.mounted) return;
    await runGuarded(context, () async {
      await ref.read(groupsRepositoryProvider).addGuest(group.id, name);
      ref.invalidate(membersProvider(group.id));
    });
  }

  Future<void> _onTap(
    BuildContext context,
    WidgetRef ref,
    Member m,
    Member? me,
  ) async {
    final repo = ref.read(groupsRepositoryProvider);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(m.displayName)),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Umbenennen'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            if (m.isGuest)
              ListTile(
                leading: const Icon(Icons.how_to_reg),
                title: const Text('Das bin ich'),
                subtitle: const Text(
                  'Übernimmt die Abende dieses Gasts in dein Konto',
                ),
                onTap: () => Navigator.pop(context, 'claim'),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'rename':
        final name = await showTextDialog(
          context,
          title: 'Umbenennen',
          initial: m.displayName,
          capitalization: TextCapitalization.words,
        );
        if (name == null || !context.mounted) return;
        await runGuarded(context, () => repo.renameMember(m.id, name));
      case 'claim':
        final ok = await confirmDialog(
          context,
          title: '„${m.displayName}“ übernehmen?',
          message:
              'Alle Abende und offenen Beträge dieses Gasts werden '
              'deinem Konto zugeordnet.',
        );
        if (!ok || !context.mounted) return;
        await runGuarded(
          context,
          () => repo.claimGuest(m.id),
          success: 'Übernommen',
        );
    }
    ref.invalidate(membersProvider(group.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(group.id));
    final userId = ref.watch(currentUserProvider)?.id;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'members-fab',
        onPressed: () => _addGuest(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Gast'),
      ),
      body: AsyncView(
        value: members,
        onRetry: () => ref.invalidate(membersProvider(group.id)),
        data: (list) {
          final me = list.where((m) => m.userId == userId).firstOrNull;
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              ListTile(
                leading: const Icon(Icons.key),
                title: Text('Einladungscode: ${group.inviteCode}'),
                subtitle: const Text(
                  'Freunde treten unter „Runden“ mit diesem Code bei. '
                  'Wer keine App hat, kommt als Gast dazu.',
                ),
              ),
              const Divider(),
              for (final m in list)
                ListTile(
                  leading: CircleAvatar(
                    child: Icon(
                      m.isGuest ? Icons.person_outline : Icons.person,
                    ),
                  ),
                  title: Text(
                    m.displayName + (m.userId == userId ? ' (du)' : ''),
                  ),
                  subtitle: Text(switch (m.role) {
                    'owner' => 'Gründer',
                    'admin' => 'Admin',
                    _ => m.isGuest ? 'Gast ohne App' : 'Mitglied',
                  }),
                  onTap: () => _onTap(context, ref, m, me),
                ),
            ],
          );
        },
      ),
    );
  }
}
