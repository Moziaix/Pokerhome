import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money.dart';
import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../groups/domain/models.dart';
import '../data/stats_repository.dart';
import '../domain/stats.dart';

class StatsTab extends ConsumerStatefulWidget {
  const StatsTab({super.key, required this.group});

  final Group group;

  @override
  ConsumerState<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends ConsumerState<StatsTab> {
  int? _year;

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(sessionResultsProvider(widget.group.id));
    final members = ref.watch(membersProvider(widget.group.id));
    final names = {
      for (final m in members.value ?? const <Member>[]) m.id: m.displayName,
    };
    final currency = widget.group.currency;
    final theme = Theme.of(context);

    return AsyncView(
      value: results,
      onRetry: () => ref.invalidate(sessionResultsProvider(widget.group.id)),
      data: (list) {
        if (list.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Sobald der erste Abend abgerechnet ist, siehst du hier die Rangliste.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final years = yearsPlayed(list);
        final board = leaderboard(list, year: _year);
        final sessionCount = list
            .where((r) => _year == null || r.playedOn.year == _year)
            .map((r) => r.sessionId)
            .toSet()
            .length;
        return RefreshIndicator(
          onRefresh: () =>
              ref.refresh(sessionResultsProvider(widget.group.id).future),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Gesamt'),
                      selected: _year == null,
                      onSelected: (_) => setState(() => _year = null),
                    ),
                    for (final y in years)
                      ChoiceChip(
                        label: Text('$y'),
                        selected: _year == y,
                        onSelected: (_) => setState(() => _year = y),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '$sessionCount Abende',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              for (final (i, s) in board.indexed)
                _PlayerCard(
                  rank: i + 1,
                  name: names[s.memberId] ?? '…',
                  stats: s,
                  currency: currency,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({
    required this.rank,
    required this.name,
    required this.stats,
    required this.currency,
  });

  final int rank;
  final String name;
  final PlayerStats stats;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final medal = switch (rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '$rank.',
    };
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(medal, style: theme.textTheme.titleMedium),
                const SizedBox(width: 8),
                Expanded(child: Text(name, style: theme.textTheme.titleMedium)),
                NetText(
                  stats.netCents,
                  currency: currency,
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (stats.history.length > 1)
              SizedBox(
                height: 40,
                width: double.infinity,
                child: CustomPaint(
                  painter: _Sparkline(
                    stats.history,
                    color: theme.colorScheme.primary,
                    zeroColor: theme.colorScheme.outlineVariant,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _Kpi('Abende', '${stats.sessions}'),
                _Kpi('Gewonnen', '${(stats.winRate * 100).round()} %'),
                _Kpi(
                  'Ø pro Abend',
                  formatCents(
                    stats.averageCents,
                    currency: currency,
                    signed: true,
                  ),
                ),
                _Kpi('ROI', '${stats.roi.toStringAsFixed(0)} %'),
                _Kpi(
                  'Bester',
                  formatCents(
                    stats.bestCents,
                    currency: currency,
                    signed: true,
                  ),
                ),
                _Kpi(
                  'Schlechtester',
                  formatCents(
                    stats.worstCents,
                    currency: currency,
                    signed: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        Text(label, style: t.bodySmall),
      ],
    );
  }
}

/// Verlauf des kumulierten Gewinns als kleine Linie.
class _Sparkline extends CustomPainter {
  _Sparkline(this.values, {required this.color, required this.zeroColor});

  final List<int> values;
  final Color color;
  final Color zeroColor;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [0, ...values];
    final maxV = all.reduce((a, b) => a > b ? a : b).toDouble();
    final minV = all.reduce((a, b) => a < b ? a : b).toDouble();
    final range = (maxV - minV) == 0 ? 1.0 : maxV - minV;
    double y(num v) => size.height - (v - minV) / range * size.height;
    double x(int i) => all.length == 1 ? 0 : i / (all.length - 1) * size.width;

    canvas.drawLine(
      Offset(0, y(0)),
      Offset(size.width, y(0)),
      Paint()
        ..color = zeroColor
        ..strokeWidth = 1,
    );
    final path = Path()..moveTo(x(0), y(all[0]));
    for (var i = 1; i < all.length; i++) {
      path.lineTo(x(i), y(all[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Sparkline old) => old.values != values;
}
