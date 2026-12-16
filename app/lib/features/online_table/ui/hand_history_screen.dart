import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../data/online_repository.dart';
import '../domain/format.dart';
import '../domain/models.dart';
import '../state/table_controller.dart';
import 'playing_card.dart';

/// Handverlauf: Hände dieser Sitzung (sofort) und gespeicherte Hände (Supabase).
class HandHistoryScreen extends ConsumerWidget {
  const HandHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(
      onlineTableProvider.select((s) => s.handsThisSession),
    );
    final saved = ref.watch(myOnlineHandsProvider);
    final myId = ref.watch(currentUserProvider)?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Handverlauf')),
      body: AsyncView(
        value: saved,
        onRetry: () => ref.invalidate(myOnlineHandsProvider),
        data: (stored) {
          final ids = {for (final h in session) h.handId};
          final hands = [
            ...session,
            ...stored.where((h) => !ids.contains(h.handId)),
          ];
          if (hands.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Noch keine Online-Hände gespielt.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(myOnlineHandsProvider.future),
            child: ListView.builder(
              itemCount: hands.length,
              itemBuilder: (_, i) => HandTile(hand: hands[i], myId: myId),
            ),
          );
        },
      ),
    );
  }
}

class HandTile extends StatelessWidget {
  const HandTile({super.key, required this.hand, required this.myId});
  final HandRecord hand;
  final String? myId;

  @override
  Widget build(BuildContext context) {
    final me = myId == null ? null : hand.player(myId!);
    final winners = {
      for (final p in hand.pots)
        for (final w in p.winners) hand.nameOf(w.playerId),
    }.join(' & ');
    final when = hand.endedAt == null
        ? ''
        : ' · ${DateFormat('d.M. HH:mm', 'de_AT').format(hand.endedAt!.toLocal())}';
    return ExpansionTile(
      leading: me == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in me.holeCards) PlayingCard(card: c, size: 0.6),
              ],
            ),
      title: Text(
        'Hand #${hand.handNumber} · Pot ${formatChips(hand.totalPot)}',
      ),
      subtitle: Text('Gewinner: $winners$when'),
      trailing: me == null
          ? null
          : Text(
              formatChips(me.net, signed: true),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: me.net > 0
                    ? Colors.green.shade700
                    : me.net < 0
                    ? Colors.red.shade700
                    : null,
              ),
            ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hand.board.isNotEmpty)
          Row(
            children: [
              for (final c in hand.board) PlayingCard(card: c, size: 0.7),
            ],
          ),
        for (final street in Street.values) ..._streetLines(context, street),
        for (final s in hand.showdown)
          Text(
            '${hand.nameOf(s.playerId)} zeigt ${s.holeCards.map(cardLabel).join(' ')}: ${s.handName}',
          ),
        for (final (i, p) in hand.pots.indexed)
          Text(
            '${hand.pots.length > 1 ? (i == 0 ? 'Hauptpot' : 'Side-Pot $i') : 'Pot'} '
            '${formatChips(p.amount)} an ${p.winners.map((w) => '${hand.nameOf(w.playerId)} (${formatChips(w.amount)})').join(', ')}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
      ],
    );
  }

  List<Widget> _streetLines(BuildContext context, Street street) {
    final actions = hand.actions.where((a) => a.street == street).toList();
    if (actions.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          streetLabel(street),
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ),
      for (final a in actions) Text(describeAction(a, hand.nameOf(a.playerId))),
    ];
  }
}
