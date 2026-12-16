import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../data/online_repository.dart';
import '../domain/format.dart';
import '../domain/models.dart';

/// Online-Statistik: alle Spieler aus gemeinsamen Online-Händen, nach Spielgeld-Bilanz.
class OnlineStatsScreen extends ConsumerWidget {
  const OnlineStatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(onlineStatsProvider(null));
    final myId = ref.watch(currentUserProvider)?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Online-Statistik')),
      body: AsyncView(
        value: stats,
        onRetry: () => ref.invalidate(onlineStatsProvider(null)),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nach deiner ersten Online-Hand siehst du hier deine Statistik.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(onlineStatsProvider(null).future),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Aus allen Online-Händen, an denen du beteiligt warst. Nur Spielgeld.',
                  ),
                ),
                for (final (i, s) in list.indexed)
                  StatsCard(rank: i + 1, stats: s, isMe: s.userId == myId),
              ],
            ),
          );
        },
      ),
    );
  }
}

class StatsCard extends StatelessWidget {
  const StatsCard({
    super.key,
    required this.rank,
    required this.stats,
    required this.isMe,
  });
  final int rank;
  final OnlineStats stats;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String pct(double v) => '${v.toStringAsFixed(0)} %';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: isMe ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('$rank.', style: theme.textTheme.titleMedium),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isMe ? '${stats.displayName} (du)' : stats.displayName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  formatChips(stats.netChips, signed: true),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: stats.netChips >= 0
                        ? Colors.green.shade700
                        : Colors.red.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _kv('Hände', '${stats.handsPlayed}'),
                _kv('Gewonnen', pct(stats.winRatePct)),
                _kv('VPIP', pct(stats.vpipPct)),
                _kv('PFR', pct(stats.pfrPct)),
                _kv('Showdowns', '${stats.showdownsWon}/${stats.showdowns}'),
                _kv('Größter Pot', formatChips(stats.biggestPotWonChips)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(k, style: const TextStyle(fontSize: 11)),
      Text(v, style: const TextStyle(fontWeight: FontWeight.bold)),
    ],
  );
}
