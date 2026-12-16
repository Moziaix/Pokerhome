import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money.dart';
import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../stats/data/stats_repository.dart';
import '../data/home_game_repository.dart';
import '../domain/models.dart';
import '../domain/settlement.dart';

/// Endstände eintragen, Summe prüfen, Überweisungen anzeigen, abschließen.
class FinishSessionScreen extends ConsumerStatefulWidget {
  const FinishSessionScreen({
    super.key,
    required this.groupId,
    required this.sessionId,
  });

  final String groupId;
  final String sessionId;

  @override
  ConsumerState<FinishSessionScreen> createState() =>
      _FinishSessionScreenState();
}

class _FinishSessionScreenState extends ConsumerState<FinishSessionScreen> {
  final Map<String, TextEditingController> _controllers = {};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(SessionPlayer p) =>
      _controllers.putIfAbsent(p.id, () {
        final c = TextEditingController();
        c.addListener(() => setState(() {}));
        return c;
      });

  Map<String, int?> _cashOuts(SessionDetail d) => {
    for (final p in d.players) p.id: parseEuroToCents(_controllerFor(p).text),
  };

  Future<void> _finish(SessionDetail d, List<Transfer> transfers) async {
    final cashOuts = _cashOuts(d).map((k, v) => MapEntry(k, v!));
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      () => ref
          .read(homeGameRepositoryProvider)
          .finishSession(widget.sessionId, cashOuts, transfers),
      success: 'Abend abgeschlossen',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(sessionDetailProvider(widget.sessionId));
      ref.invalidate(sessionsProvider(widget.groupId));
      ref.invalidate(settlementsProvider(widget.groupId));
      ref.invalidate(sessionResultsProvider(widget.groupId));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(sessionDetailProvider(widget.sessionId));
    final currency =
        ref.watch(groupProvider(widget.groupId)).value?.currency ?? 'EUR';
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Abrechnen')),
      body: AsyncView(
        value: detail,
        data: (d) {
          final cashOuts = _cashOuts(d);
          final complete = cashOuts.values.every((v) => v != null);
          final entered = cashOuts.values.fold<int>(
            0,
            (sum, v) => sum + (v ?? 0),
          );
          final diff = entered - d.potCents;

          List<Transfer> transfers = const [];
          if (complete && diff == 0) {
            transfers = settle({
              for (final p in d.players)
                p.memberId: cashOuts[p.id]! - p.buyInCents,
            });
          }
          final names = {for (final p in d.players) p.memberId: p.name};

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Wie viel hat jeder am Ende vor sich liegen?',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Chips in Euro umgerechnet. 0 für alle, die ausgeschieden sind.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              for (final p in d.players)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name, style: theme.textTheme.titleSmall),
                            Text(
                              'rein ${formatCents(p.buyInCents, currency: currency)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _controllerFor(p),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textAlign: TextAlign.end,
                          decoration: const InputDecoration(
                            isDense: true,
                            suffixText: '€',
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 92,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: cashOuts[p.id] == null
                              ? const Text('–')
                              : NetText(
                                  cashOuts[p.id]! - p.buyInCents,
                                  currency: currency,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              _SumRow(
                pot: d.potCents,
                entered: entered,
                diff: diff,
                complete: complete,
                currency: currency,
              ),
              if (transfers.isNotEmpty || (complete && diff == 0)) ...[
                const SizedBox(height: 16),
                Text('Wer zahlt wem', style: theme.textTheme.titleMedium),
                if (transfers.isEmpty)
                  const ListTile(title: Text('Niemand muss etwas zahlen.')),
                for (final t in transfers)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.arrow_forward),
                    title: Text('${names[t.from]} → ${names[t.to]}'),
                    trailing: Text(
                      formatCents(t.cents, currency: currency),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: (!_busy && complete && diff == 0)
                    ? () => _finish(d, transfers)
                    : null,
                icon: const Icon(Icons.check),
                label: const Text('Abschließen'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  const _SumRow({
    required this.pot,
    required this.entered,
    required this.diff,
    required this.complete,
    required this.currency,
  });

  final int pot;
  final int entered;
  final int diff;
  final bool complete;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String hint;
    Color? color;
    if (!complete) {
      hint = 'Noch nicht alle Endstände eingetragen';
    } else if (diff == 0) {
      hint = 'Passt genau ✓';
      color = Colors.green.shade700;
    } else if (diff > 0) {
      hint = '${formatCents(diff, currency: currency)} zu viel eingetragen';
      color = theme.colorScheme.error;
    } else {
      hint = '${formatCents(-diff, currency: currency)} fehlen noch';
      color = theme.colorScheme.error;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pot ${formatCents(pot, currency: currency)} · eingetragen ${formatCents(entered, currency: currency)}',
        ),
        Text(hint, style: theme.textTheme.titleSmall?.copyWith(color: color)),
      ],
    );
  }
}
