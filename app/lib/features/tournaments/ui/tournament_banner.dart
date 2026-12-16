import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../online_table/domain/format.dart';
import '../../online_table/domain/models.dart';
import '../../online_table/state/table_controller.dart';
import '../domain/tournament.dart';

/// Kopfzeile am Turniertisch: Anmeldung/Start, Level-Uhr, nächste Blinds, Spieler übrig.
class TournamentBanner extends ConsumerWidget {
  const TournamentBanner({
    super.key,
    required this.info,
    required this.snapshot,
  });
  final TournamentInfo info;
  final TableSnapshot snapshot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final st = ref.watch(onlineTableProvider);
    final ctrl = ref.read(onlineTableProvider.notifier);
    final isHost = st.myPlayerId != null && st.myPlayerId == info.hostId;

    return Card(
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: switch (info.status) {
          TournamentStatus.registering => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(info.name, style: theme.textTheme.titleMedium),
              Text(
                '${info.entrants} angemeldet · Start-Stack ${formatChips(snapshot.startingStack)}',
              ),
              const SizedBox(height: 8),
              if (isHost)
                FilledButton.icon(
                  icon: const Icon(Icons.flag),
                  label: const Text('Turnier starten'),
                  onPressed: info.entrants >= 2 ? ctrl.startTournament : null,
                )
              else
                const Text(
                  'Warte, bis der Gastgeber das Turnier startet …',
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
            ],
          ),
          TournamentStatus.running => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.onBreak ? 'Pause' : 'Level ${info.level}',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'Blinds ${formatChips(snapshot.smallBlind)}/${formatChips(snapshot.bigBlind)}'
                      '${snapshot.ante > 0 ? ' · Ante ${formatChips(snapshot.ante)}' : ''}',
                    ),
                    Text(
                      'Danach ${formatChips(info.nextSmallBlind)}/${formatChips(info.nextBigBlind)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  LevelClock(endsAt: info.levelEndsAt),
                  Text('${info.playersLeft} von ${info.entrants} übrig'),
                ],
              ),
            ],
          ),
          TournamentStatus.finished => Text(
            '${info.name} ist beendet',
            style: theme.textTheme.titleMedium,
          ),
        },
      ),
    );
  }
}

/// Countdown bis zum nächsten Level, z. B. "07:42".
class LevelClock extends StatefulWidget {
  const LevelClock({super.key, required this.endsAt});
  final DateTime? endsAt;

  @override
  State<LevelClock> createState() => _LevelClockState();
}

class _LevelClockState extends State<LevelClock> {
  late final Timer _t = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.endsAt;
    if (end == null) return const SizedBox.shrink();
    final left = end.difference(DateTime.now());
    return Text(
      formatClock(left),
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}

String formatClock(Duration d) {
  if (d.isNegative) return '00:00';
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Endstand nach dem Turnier.
class TournamentResultsCard extends StatelessWidget {
  const TournamentResultsCard({
    super.key,
    required this.results,
    this.myPlayerId,
  });
  final List<TournamentResult> results;
  final String? myPlayerId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Endstand', style: theme.textTheme.titleMedium),
            for (final r in results)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Text(placeLabel(r.place)),
                title: Text(
                  r.name,
                  style: r.playerId == myPlayerId
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null,
                ),
                subtitle: r.knockouts > 0 || r.rebuys > 0
                    ? Text(
                        [
                          if (r.knockouts > 0)
                            '${r.knockouts} Knockout${r.knockouts == 1 ? '' : 's'}',
                          if (r.rebuys > 0)
                            '${r.rebuys} Rebuy${r.rebuys == 1 ? '' : 's'}',
                        ].join(' · '),
                      )
                    : null,
                trailing: r.prize > 0
                    ? Text('${formatChips(r.prize)} Chips')
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
