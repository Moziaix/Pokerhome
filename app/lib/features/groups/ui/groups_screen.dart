import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../data/groups_repository.dart';

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await showTextDialog(
      context,
      title: 'Neue Runde gründen',
      label: 'Name, z. B. Donnerstagsrunde',
      confirm: 'Gründen',
    );
    if (name == null || !context.mounted) return;
    await runGuarded(context, () async {
      final g = await ref.read(groupsRepositoryProvider).create(name);
      ref.invalidate(myGroupsProvider);
      if (context.mounted) context.go('/groups/${g.id}');
    });
  }

  Future<void> _join(BuildContext context, WidgetRef ref) async {
    final code = await showTextDialog(
      context,
      title: 'Runde beitreten',
      label: 'Einladungscode',
      confirm: 'Beitreten',
      capitalization: TextCapitalization.characters,
    );
    if (code == null || !context.mounted) return;
    await runGuarded(context, () async {
      final g = await ref.read(groupsRepositoryProvider).join(code);
      ref.invalidate(myGroupsProvider);
      if (context.mounted) context.go('/groups/${g.id}');
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(myGroupsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meine Runden'),
        actions: [
          IconButton(
            tooltip: 'Mit Code beitreten',
            icon: const Icon(Icons.qr_code_2),
            onPressed: () => _join(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Runde gründen'),
      ),
      body: AsyncView(
        value: groups,
        onRetry: () => ref.invalidate(myGroupsProvider),
        data: (list) {
          if (list.isEmpty) {
            return _EmptyGroups(
              onCreate: () => _create(context, ref),
              onJoin: () => _join(context, ref),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(myGroupsProvider.future),
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final g = list[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(g.name.characters.first)),
                  title: Text(g.name),
                  subtitle: Text('Code ${g.inviteCode}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/groups/${g.id}'),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _EmptyGroups extends StatelessWidget {
  const _EmptyGroups({required this.onCreate, required this.onJoin});

  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.groups, size: 72),
            const SizedBox(height: 16),
            Text(
              'Noch keine Runde',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Gründe eine Runde für deine Pokerfreunde oder tritt mit dem '
              'Einladungscode einer bestehenden Runde bei.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('Runde gründen'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onJoin,
              icon: const Icon(Icons.login),
              label: const Text('Mit Code beitreten'),
            ),
          ],
        ),
      ),
    );
  }
}
