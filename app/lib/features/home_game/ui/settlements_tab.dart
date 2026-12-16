import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money.dart';
import '../../../core/widgets.dart';
import '../../groups/domain/models.dart';
import '../data/home_game_repository.dart';
import '../domain/models.dart';

/// Offene Beträge über alle Abende, abhakbar.
class SettlementsTab extends ConsumerStatefulWidget {
  const SettlementsTab({super.key, required this.group});

  final Group group;

  @override
  ConsumerState<SettlementsTab> createState() => _SettlementsTabState();
}

class _SettlementsTabState extends ConsumerState<SettlementsTab> {
  bool _showPaid = false;

  Future<void> _toggle(Settlement t, bool paid) async {
    await runGuarded(
      context,
      () => ref.read(homeGameRepositoryProvider).setPaid(t.id, paid),
    );
    ref.invalidate(settlementsProvider(widget.group.id));
  }

  @override
  Widget build(BuildContext context) {
    final settlements = ref.watch(settlementsProvider(widget.group.id));
    final currency = widget.group.currency;
    final date = DateFormat('d. M.', 'de_AT');
    final theme = Theme.of(context);
    return AsyncView(
      value: settlements,
      onRetry: () => ref.invalidate(settlementsProvider(widget.group.id)),
      data: (all) {
        final open = all.where((t) => !t.isPaid).toList();
        final shown = _showPaid ? all : open;

        // Offener Saldo pro Person (positiv = bekommt Geld).
        final balance = <String, int>{};
        for (final t in open) {
          balance[t.toName] = (balance[t.toName] ?? 0) + t.cents;
          balance[t.fromName] = (balance[t.fromName] ?? 0) - t.cents;
        }
        final balances = balance.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        return RefreshIndicator(
          onRefresh: () =>
              ref.refresh(settlementsProvider(widget.group.id).future),
          child: ListView(
            children: [
              if (open.isEmpty)
                const ListTile(
                  leading: Icon(Icons.celebration),
                  title: Text('Alles beglichen'),
                  subtitle: Text('Keine offenen Beträge in dieser Runde.'),
                ),
              if (balances.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    'Offener Saldo',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                for (final e in balances)
                  ListTile(
                    dense: true,
                    title: Text(e.key),
                    trailing: NetText(e.value, currency: currency),
                  ),
                const Divider(),
              ],
              SwitchListTile(
                title: const Text('Auch bezahlte anzeigen'),
                value: _showPaid,
                onChanged: (v) => setState(() => _showPaid = v),
              ),
              for (final t in shown)
                CheckboxListTile(
                  value: t.isPaid,
                  onChanged: (v) => _toggle(t, v!),
                  title: Text('${t.fromName} → ${t.toName}'),
                  subtitle: Text(
                    '${t.sessionTitle}, ${date.format(t.playedOn)}',
                  ),
                  secondary: Text(
                    formatCents(t.cents, currency: currency),
                    style: theme.textTheme.titleMedium?.copyWith(
                      decoration: t.isPaid ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Nur eine Notiz: Die App wickelt kein Geld ab.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
