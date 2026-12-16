import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/money.dart';
import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../groups/domain/models.dart';
import '../data/home_game_repository.dart';
import '../domain/models.dart';
import '../domain/settlement.dart';
import '../domain/share_text.dart';

class SessionScreen extends ConsumerWidget {
  const SessionScreen({
    super.key,
    required this.groupId,
    required this.sessionId,
  });

  final String groupId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(sessionDetailProvider(sessionId));
    final group = ref.watch(groupProvider(groupId));
    return AsyncView(
      value: detail,
      onRetry: () => ref.invalidate(sessionDetailProvider(sessionId)),
      data: (d) {
        final currency = group.value?.currency ?? 'EUR';
        return d.session.isRunning
            ? _RunningSession(detail: d, currency: currency)
            : _FinishedSession(detail: d, currency: currency);
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Laufender Abend
// ---------------------------------------------------------------------------

class _RunningSession extends ConsumerWidget {
  const _RunningSession({required this.detail, required this.currency});

  final SessionDetail detail;
  final String currency;

  GameSession get s => detail.session;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(sessionDetailProvider(s.id));
  }

  Future<void> _rebuy(
    BuildContext context,
    WidgetRef ref,
    SessionPlayer p, {
    BuyInKind kind = BuyInKind.rebuy,
    int? cents,
  }) async {
    final amount = cents ?? s.defaultBuyInCents;
    final ok = await runGuarded(
      context,
      () => ref.read(homeGameRepositoryProvider).addBuyIn(p.id, kind, amount),
    );
    if (ok && context.mounted) {
      _refresh(ref);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${kind.label} ${formatCents(amount, currency: currency)} für ${p.name}',
            ),
          ),
        );
    }
  }

  Future<void> _playerSheet(
    BuildContext context,
    WidgetRef ref,
    SessionPlayer p,
  ) async {
    final repo = ref.read(homeGameRepositoryProvider);
    final time = DateFormat.Hm('de_AT');
    final action = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                p.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: Text(
                'Gesamt ${formatCents(p.buyInCents, currency: currency)}',
              ),
            ),
            for (final b in p.buyIns)
              ListTile(
                dense: true,
                leading: const Icon(Icons.payments_outlined),
                title: Text(
                  '${b.kind.label} ${formatCents(b.cents, currency: currency)}',
                ),
                subtitle: Text(time.format(b.createdAt.toLocal())),
                trailing: IconButton(
                  tooltip: 'Löschen',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => Navigator.pop(context, b),
                ),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Anderer Betrag'),
              onTap: () => Navigator.pop(context, 'custom'),
            ),
            ListTile(
              leading: const Icon(Icons.add_card),
              title: const Text('Add-on'),
              onTap: () => Navigator.pop(context, 'addon'),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove),
              title: const Text('Aus dem Abend entfernen'),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action is BuyIn) {
      await runGuarded(
        context,
        () => repo.removeBuyIn(action.id),
        success: 'Buchung gelöscht',
      );
    } else if (action == 'custom' || action == 'addon') {
      final cents = await showAmountDialog(
        context,
        title: action == 'addon' ? 'Add-on' : 'Rebuy-Betrag',
        initialCents: s.defaultBuyInCents,
      );
      if (cents == null || !context.mounted) return;
      await _rebuy(
        context,
        ref,
        p,
        kind: action == 'addon' ? BuyInKind.addOn : BuyInKind.rebuy,
        cents: cents,
      );
      return;
    } else if (action == 'remove') {
      final ok = await confirmDialog(
        context,
        title: '${p.name} entfernen?',
        message: 'Alle Buy-ins von ${p.name} an diesem Abend werden gelöscht.',
        confirm: 'Entfernen',
      );
      if (!ok || !context.mounted) return;
      await runGuarded(context, () => repo.removePlayer(p.id));
    }
    _refresh(ref);
  }

  Future<void> _addPlayer(BuildContext context, WidgetRef ref) async {
    final members = await ref.read(membersProvider(s.groupId).future);
    final inSession = detail.players.map((p) => p.memberId).toSet();
    final candidates = members.where((m) => !inSession.contains(m.id)).toList();
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<Member>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (candidates.isEmpty)
              const ListTile(
                title: Text(
                  'Alle Mitglieder sind schon dabei. '
                  'Neue Gäste legst du unter „Mitglieder“ an.',
                ),
              ),
            for (final m in candidates)
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: Text(m.displayName),
                onTap: () => Navigator.pop(context, m),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    await runGuarded(
      context,
      () => ref
          .read(homeGameRepositoryProvider)
          .addPlayer(s.id, picked.id, buyInCents: s.defaultBuyInCents),
    );
    _refresh(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'Abend löschen?',
      message: 'Alle Buy-ins dieses Abends gehen verloren.',
      confirm: 'Löschen',
    );
    if (!ok || !context.mounted) return;
    final done = await runGuarded(
      context,
      () => ref.read(homeGameRepositoryProvider).deleteSession(s.id),
    );
    if (done && context.mounted) {
      ref.invalidate(sessionsProvider(s.groupId));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: [
          IconButton(
            tooltip: 'Blind-Timer',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => context.go('/timer'),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'delete' ? _delete(context, ref) : null,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('Abend löschen')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: detail.players.isEmpty
                ? null
                : () => context.go(
                    '/groups/${s.groupId}/sessions/${s.id}/finish',
                  ),
            icon: const Icon(Icons.flag),
            label: const Text('Abend beenden & abrechnen'),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Spieler hinzufügen',
        onPressed: () => _addPlayer(context, ref),
        child: const Icon(Icons.person_add),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(sessionDetailProvider(s.id).future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _Figure(
                      label: 'Im Pot',
                      value: formatCents(detail.potCents, currency: currency),
                    ),
                    _Figure(
                      label: 'Spieler',
                      value: '${detail.players.length}',
                    ),
                    _Figure(
                      label: 'Buy-in',
                      value: formatCents(
                        s.defaultBuyInCents,
                        currency: currency,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Tippe auf + für einen Rebuy, auf den Namen für Details.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            for (final p in detail.players)
              ListTile(
                title: Text(p.name),
                subtitle: Text(
                  p.rebuyCount == 0 ? 'Buy-in' : '${p.rebuyCount}× nachgekauft',
                ),
                onTap: () => _playerSheet(context, ref, p),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatCents(p.buyInCents, currency: currency),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Rebuy',
                      icon: const Icon(Icons.add),
                      onPressed: () => _rebuy(context, ref, p),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(value, style: t.titleLarge),
        Text(label, style: t.bodySmall),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Abgeschlossener Abend
// ---------------------------------------------------------------------------

class _FinishedSession extends ConsumerWidget {
  const _FinishedSession({required this.detail, required this.currency});

  final SessionDetail detail;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = detail.session;
    final settlements = ref.watch(settlementsProvider(s.groupId));
    final ranked = [...detail.players]
      ..sort((a, b) => (b.netCents ?? 0).compareTo(a.netCents ?? 0));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: [
          IconButton(
            tooltip: 'Ergebnis teilen',
            icon: const Icon(Icons.share),
            onPressed: () {
              final transfers = (settlements.value ?? [])
                  .where((t) => t.sessionId == s.id)
                  .map(
                    (t) => Transfer(
                      from: t.fromMemberId,
                      to: t.toMemberId,
                      cents: t.cents,
                    ),
                  )
                  .toList();
              SharePlus.instance.share(
                ShareParams(
                  text: buildShareText(
                    detail: detail,
                    transfers: transfers,
                    currency: currency,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          ListTile(
            title: Text(
              DateFormat('EEEE, d. MMMM yyyy', 'de_AT').format(s.playedOn),
            ),
            subtitle: Text(
              'Pot ${formatCents(detail.potCents, currency: currency)}',
            ),
          ),
          const Divider(),
          for (final (i, p) in ranked.indexed)
            ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(p.name),
              subtitle: Text(
                'Rein ${formatCents(p.buyInCents, currency: currency)} · '
                'Raus ${formatCents(p.cashOutCents ?? 0, currency: currency)}',
              ),
              trailing: NetText(p.netCents ?? 0, currency: currency),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Wer zahlt wem', style: theme.textTheme.titleMedium),
          ),
          AsyncView(
            value: settlements,
            data: (all) {
              final list = all.where((t) => t.sessionId == s.id).toList();
              if (list.isEmpty) {
                return const ListTile(
                  title: Text('Niemand muss etwas zahlen.'),
                );
              }
              return Column(
                children: [
                  for (final t in list)
                    CheckboxListTile(
                      value: t.isPaid,
                      title: Text('${t.fromName} → ${t.toName}'),
                      subtitle: Text(t.isPaid ? 'bezahlt' : 'offen'),
                      secondary: Text(
                        formatCents(t.cents, currency: currency),
                        style: theme.textTheme.titleMedium,
                      ),
                      onChanged: (v) async {
                        await runGuarded(
                          context,
                          () => ref
                              .read(homeGameRepositoryProvider)
                              .setPaid(t.id, v!),
                        );
                        ref.invalidate(settlementsProvider(s.groupId));
                      },
                    ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Die App wickelt kein Geld ab. Bezahlt wird untereinander, '
              'hier wird es nur abgehakt.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
