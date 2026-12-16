import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../data/table_connection.dart';
import '../domain/format.dart';
import '../state/table_controller.dart';
import 'table_view.dart';

/// Tab "Online": Lobby oder laufender Tisch.
class OnlineScreen extends ConsumerWidget {
  const OnlineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(onlineTableProvider.select((s) => s.status));
    final connected = status == ConnectionStatus.connected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Online-Tisch'),
        actions: [
          IconButton(
            tooltip: 'Handverlauf',
            icon: const Icon(Icons.history),
            onPressed: () => context.go('/online/history'),
          ),
          IconButton(
            tooltip: 'Online-Statistik',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => context.go('/online/stats'),
          ),
          if (connected)
            IconButton(
              tooltip: 'Tisch verlassen',
              icon: const Icon(Icons.logout),
              onPressed: () => ref.read(onlineTableProvider.notifier).leave(),
            ),
        ],
      ),
      body: switch (status) {
        ConnectionStatus.connected => const TableView(),
        ConnectionStatus.connecting => const Center(
          child: CircularProgressIndicator(),
        ),
        ConnectionStatus.disconnected => const _Lobby(),
      },
    );
  }
}

const _blindLevels = [(5, 10), (25, 50), (50, 100)];

class _Lobby extends ConsumerStatefulWidget {
  const _Lobby();

  @override
  ConsumerState<_Lobby> createState() => _LobbyState();
}

class _LobbyState extends ConsumerState<_Lobby> {
  String? _groupId;
  int _level = 0;

  @override
  Widget build(BuildContext context) {
    ref.listen(onlineTableProvider.select((s) => s.error), (_, error) {
      if (error != null) {
        showSnack(context, error);
        ref.read(onlineTableProvider.notifier).clearError();
      }
    });
    final groups = ref.watch(myGroupsProvider);
    final (sb, bb) = _blindLevels[_level];
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Spiel Texas Hold’em mit deiner Runde, wo immer ihr gerade seid.',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Nur Spielgeld: Online-Chips haben keinen Geldwert und '
              'tauchen nie in der Abrechnung deiner Home-Games auf.',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Runde', style: theme.textTheme.labelLarge),
        AsyncView(
          value: groups,
          onRetry: () => ref.invalidate(myGroupsProvider),
          data: (list) => DropdownButton<String?>(
            isExpanded: true,
            value: _groupId,
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Offener Tisch (ohne Runde)'),
              ),
              for (final g in list)
                DropdownMenuItem(value: g.id, child: Text(g.name)),
            ],
            onChanged: (v) => setState(() => _groupId = v),
          ),
        ),
        const SizedBox(height: 16),
        Text('Blinds', style: theme.textTheme.labelLarge),
        Wrap(
          spacing: 8,
          children: [
            for (final (i, (s, b)) in _blindLevels.indexed)
              ChoiceChip(
                label: Text('${formatChips(s)}/${formatChips(b)}'),
                selected: _level == i,
                onSelected: (_) => setState(() => _level = i),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Start-Stack: ${formatChips(bb * 100)} Spielgeld-Chips (100 Big Blinds). '
          'Gibt es schon einen Tisch deiner Runde, setzt du dich dort dazu.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('An den Tisch setzen'),
          onPressed: () => ref
              .read(onlineTableProvider.notifier)
              .join(
                JoinOptions(
                  groupId: _groupId,
                  smallBlind: sb,
                  bigBlind: bb,
                  startingStack: bb * 100,
                ),
              ),
        ),
      ],
    );
  }
}
