import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money.dart';
import '../../../core/widgets.dart';
import '../../groups/domain/models.dart';
import '../data/home_game_repository.dart';

class SessionsTab extends ConsumerWidget {
  const SessionsTab({super.key, required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsProvider(group.id));
    final date = DateFormat('EEE, d. MMM yyyy', 'de_AT');
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'sessions-fab',
        onPressed: () => context.go('/groups/${group.id}/new-session'),
        icon: const Icon(Icons.add),
        label: const Text('Neuer Abend'),
      ),
      body: AsyncView(
        value: sessions,
        onRetry: () => ref.invalidate(sessionsProvider(group.id)),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Noch keine Abende.\nLeg den ersten an und tippe die '
                  'Buy-ins einfach mit.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(sessionsProvider(group.id).future),
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final s = list[i];
                return ListTile(
                  leading: Icon(
                    s.isRunning ? Icons.play_circle : Icons.check_circle,
                    color: s.isRunning
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(s.title),
                  subtitle: Text(
                    '${date.format(s.playedOn)} · Buy-in ${formatCents(s.defaultBuyInCents, currency: group.currency)}',
                  ),
                  trailing: s.isRunning
                      ? const Chip(label: Text('läuft'))
                      : const Icon(Icons.chevron_right),
                  onTap: () =>
                      context.go('/groups/${group.id}/sessions/${s.id}'),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
