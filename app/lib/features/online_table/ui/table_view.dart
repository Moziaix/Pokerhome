import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../../tournaments/domain/tournament.dart';
import '../../tournaments/ui/tournament_banner.dart';
import '../../voice/state/voice_controller.dart';
import '../domain/format.dart';
import '../domain/models.dart';
import '../state/table_controller.dart';
import 'action_bar.dart';
import 'playing_card.dart';

/// Der laufende Online-Tisch.
class TableView extends ConsumerWidget {
  const TableView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(onlineTableProvider.select((s) => s.error), (_, error) {
      if (error != null) {
        showSnack(context, error);
        ref.read(onlineTableProvider.notifier).clearError();
      }
    });
    ref.listen(onlineTableProvider.select((s) => s.info), (_, info) {
      if (info != null) {
        showSnack(context, info);
        ref.read(onlineTableProvider.notifier).clearInfo();
      }
    });
    final st = ref.watch(onlineTableProvider);
    final speaking = ref.watch(voiceProvider.select((v) => v.speaking));
    final ctrl = ref.read(onlineTableProvider.notifier);
    final s = st.snapshot;
    if (s == null) return const Center(child: CircularProgressIndicator());
    final me = st.me;
    final others = [
      for (final p in s.players)
        if (p.playerId != st.myPlayerId) p,
    ];

    final tournament = s.tournament;
    final finished = tournament?.status == TournamentStatus.finished;

    return Column(
      children: [
        if (tournament != null) TournamentBanner(info: tournament, snapshot: s),
        if (st.tournamentResults.isNotEmpty)
          TournamentResultsCard(
            results: st.tournamentResults,
            myPlayerId: st.myPlayerId,
          ),
        if (tournament == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${s.variant.label} · ${s.variant.limitLabel} · '
                    'Blinds ${formatChips(s.smallBlind)}/${formatChips(s.bigBlind)}'
                    '${s.handNumber > 0 ? ' · Hand #${s.handNumber}' : ''}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (me != null)
                  TextButton(
                    onPressed: me.sittingOut ? ctrl.sitIn : ctrl.sitOut,
                    child: Text(
                      me.sittingOut ? 'Zurück an den Tisch' : 'Pause',
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in others)
                    _SeatTile(
                      player: p,
                      snapshot: s,
                      speaking: speaking.contains(p.playerId),
                    ),
                  if (others.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Warte auf Mitspieler … Sobald jemand aus deiner Runde beitritt, geht es los.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _BoardArea(snapshot: s),
              if (s.lastHandSummary.isNotEmpty && !s.handInProgress)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(s.lastHandSummary, textAlign: TextAlign.center),
                ),
            ],
          ),
        ),
        if (me != null) _MyArea(state: st, me: me, snapshot: s),
        if (st.busted &&
            me != null &&
            me.stack == 0 &&
            (tournament == null || st.rebuyOfferUntil != null))
          Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton.icon(
              onPressed: ctrl.rebuy,
              icon: const Icon(Icons.refresh),
              label: Text(
                tournament == null
                    ? 'Neue Spielgeld-Chips (${formatChips(s.startingStack)})'
                    : 'Rebuy: ${formatChips(s.startingStack)} Chips (Turnier)',
              ),
            ),
          ),
        if (finished && st.tournamentResults.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Turnier beendet.'),
          ),
        if (st.myTurn)
          ActionBar(
            legal: st.legal!,
            pot: s.pot,
            myBet: me?.bet ?? 0,
            onAction: ctrl.act,
          ),
      ],
    );
  }
}

class _SeatTile extends StatelessWidget {
  const _SeatTile({
    required this.player,
    required this.snapshot,
    this.speaking = false,
  });
  final SeatView player;
  final TableSnapshot snapshot;

  /// Spricht gerade im Sprachchat.
  final bool speaking;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final toAct = snapshot.toActSeat == player.seat && snapshot.handInProgress;
    return Container(
      width: 150,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: toAct ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: toAct ? Border.all(color: scheme.primary, width: 2) : null,
      ),
      child: Opacity(
        opacity: player.folded || player.sittingOut ? 0.5 : 1,
        child: Column(
          children: [
            Row(
              children: [
                if (snapshot.buttonSeat == player.seat)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: CircleAvatar(
                      radius: 9,
                      child: Text('D', style: TextStyle(fontSize: 10)),
                    ),
                  ),
                Expanded(
                  child: Text(
                    player.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (speaking)
                  const Icon(
                    Icons.graphic_eq,
                    size: 14,
                    semanticLabel: 'spricht',
                  ),
                if (!player.connected)
                  const Icon(
                    Icons.wifi_off,
                    size: 14,
                    semanticLabel: 'offline',
                  ),
              ],
            ),
            Text(formatChips(player.stack)),
            if (player.shownCards.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final c in player.shownCards)
                    PlayingCard(
                      card: c,
                      size: player.shownCards.length > 2 ? 0.5 : 0.7,
                    ),
                ],
              )
            else if (player.inHand && !player.folded)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < snapshot.variant.holeCards; i++)
                    const PlayingCard(size: 0.5),
                ],
              ),
            Text(
              player.sittingOut
                  ? 'Pause'
                  : player.allIn
                  ? 'All-in'
                  : seatActionLabel(player.lastAction),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (player.bet > 0)
              Text(
                'Einsatz ${formatChips(player.bet)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (toAct)
              _TurnTimer(
                deadline: snapshot.turnDeadline,
                total: snapshot.turnSeconds,
              ),
          ],
        ),
      ),
    );
  }
}

class _BoardArea extends StatelessWidget {
  const _BoardArea({required this.snapshot});
  final TableSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1B5E20),
        borderRadius: BorderRadius.circular(80),
      ),
      child: Column(
        children: [
          Text(
            streetLabel(snapshot.street),
            style: const TextStyle(color: Colors.white70),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 5; i++)
                i < snapshot.board.length
                    ? PlayingCard(card: snapshot.board[i])
                    : const EmptyCardSlot(),
            ],
          ),
          Text(
            'Pot ${formatChips(snapshot.pot)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _MyArea extends StatelessWidget {
  const _MyArea({
    required this.state,
    required this.me,
    required this.snapshot,
  });
  final OnlineTableState state;
  final SeatView me;
  final TableSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final cards = me.shownCards.isNotEmpty ? me.shownCards : state.myCards;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          for (final c in cards)
            PlayingCard(
              card: c,
              size: cards.length > 2 ? 0.9 : 1.3,
              dimmed: me.folded,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${me.name}${snapshot.buttonSeat == me.seat ? ' (Dealer)' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('Stack ${formatChips(me.stack)}'),
                if (me.bet > 0) Text('Einsatz ${formatChips(me.bet)}'),
                if (state.myTurn)
                  _TurnTimer(
                    deadline: snapshot.turnDeadline,
                    total: snapshot.turnSeconds,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fortschrittsbalken bis zum automatischen Check/Fold.
class _TurnTimer extends StatefulWidget {
  const _TurnTimer({required this.deadline, required this.total});
  final DateTime? deadline;
  final int total;

  @override
  State<_TurnTimer> createState() => _TurnTimerState();
}

class _TurnTimerState extends State<_TurnTimer> {
  late final Timer _t = Timer.periodic(
    const Duration(milliseconds: 250),
    (_) => setState(() {}),
  );

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deadline;
    if (d == null || widget.total <= 0) return const SizedBox.shrink();
    final left = d.difference(DateTime.now()).inMilliseconds / 1000;
    final value = (left / widget.total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: LinearProgressIndicator(value: value),
    );
  }
}
