import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../leagues/data/league_repository.dart';
import '../../omaha/domain/variant.dart';
import '../../tournaments/domain/tournament.dart';
import '../../voice/ui/voice_button.dart';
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
    final isTournament = ref.watch(
      onlineTableProvider.select((s) => s.snapshot?.tournament != null),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(connected && isTournament ? 'Turnier' : 'Online-Tisch'),
        actions: [
          if (connected) const VoiceButtons(),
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
  GameVariant _variant = GameVariant.holdem;
  bool _tournament = false;
  TournamentSpeed _speed = TournamentSpeed.normal;
  bool _rebuys = false;
  String? _seasonId;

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
          'Spiel Poker mit deiner Runde, wo immer ihr gerade seid.',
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
            onChanged: (v) => setState(() {
              _groupId = v;
              _seasonId = null;
            }),
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              icon: Icon(Icons.casino_outlined),
              label: Text('Cash-Tisch'),
            ),
            ButtonSegment(
              value: true,
              icon: Icon(Icons.emoji_events_outlined),
              label: Text('Turnier'),
            ),
          ],
          selected: {_tournament},
          onSelectionChanged: (v) => setState(() => _tournament = v.first),
        ),
        const SizedBox(height: 16),
        Text('Spiel', style: theme.textTheme.labelLarge),
        Wrap(
          spacing: 8,
          children: [
            for (final v in GameVariant.values)
              ChoiceChip(
                label: Text(v.label),
                selected: _variant == v,
                onSelected: (_) => setState(() => _variant = v),
              ),
          ],
        ),
        Text(
          '${_variant.limitLabel}. ${_variant.ruleHint}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        if (_tournament) ...[
          Text('Tempo', style: theme.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            children: [
              for (final sp in TournamentSpeed.values)
                ChoiceChip(
                  label: Text(sp.label),
                  tooltip: sp.hint,
                  selected: _speed == sp,
                  onSelected: (_) => setState(() => _speed = sp),
                ),
            ],
          ),
          if (_groupId != null) _seasonPicker(_groupId!),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rebuy-Phase'),
            subtitle: const Text(
              'Wer in den ersten 3 Levels rausfliegt, darf einmal nachkaufen.',
            ),
            value: _rebuys,
            onChanged: (v) => setState(() => _rebuys = v),
          ),
          Text(
            'Sit & Go: Alle starten mit 1.500 Spielgeld-Chips, die Blinds steigen '
            'nach Zeit, der Letzte am Tisch gewinnt. Wer zuerst beitritt, ist '
            'Gastgeber und startet das Turnier.',
            style: theme.textTheme.bodySmall,
          ),
        ] else ...[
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
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: Icon(_tournament ? Icons.emoji_events : Icons.play_arrow),
          label: Text(
            _tournament
                ? 'Turnier beitreten oder eröffnen'
                : 'An den Tisch setzen',
          ),
          onPressed: () => ref
              .read(onlineTableProvider.notifier)
              .join(
                _tournament
                    ? JoinOptions(
                        groupId: _groupId,
                        variant: _variant,
                        smallBlind: 10,
                        bigBlind: 20,
                        startingStack: 1500,
                        maxSeats: _variant == GameVariant.omaha5 ? 8 : 9,
                        tournament: TournamentOptions(
                          name: _variant == GameVariant.holdem
                              ? 'Sit & Go'
                              : 'Sit & Go ${_variant.label}',
                          speed: _speed,
                          rebuyPhase: _rebuys,
                          leagueSeasonId: _seasonId,
                        ),
                      )
                    : JoinOptions(
                        groupId: _groupId,
                        variant: _variant,
                        smallBlind: sb,
                        bigBlind: bb,
                        startingStack: bb * 100,
                      ),
              ),
        ),
      ],
    );
  }

  /// Turnier zählt optional für eine laufende Saison-Liga der Runde.
  Widget _seasonPicker(String groupId) {
    final today = DateTime.now();
    final seasons = [
      for (final x in ref.watch(seasonsProvider(groupId)).value ?? const [])
        if (x.isActiveOn(today)) x,
    ];
    if (seasons.isEmpty) return const SizedBox.shrink();
    return DropdownButtonFormField<String?>(
      initialValue: _seasonId,
      decoration: const InputDecoration(labelText: 'Zählt für Liga'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Keine Liga')),
        for (final x in seasons)
          DropdownMenuItem(value: x.id, child: Text(x.name)),
      ],
      onChanged: (v) => setState(() => _seasonId = v),
    );
  }
}
