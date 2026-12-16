import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../groups/domain/models.dart';
import '../../tournaments/domain/tournament.dart';
import '../data/league_repository.dart';
import '../domain/league.dart';

/// Tab "Liga" einer Runde: Saison-Tabelle, Abende eintragen, letzte Turniere.
class LeagueTab extends ConsumerStatefulWidget {
  const LeagueTab({super.key, required this.group});
  final Group group;

  @override
  ConsumerState<LeagueTab> createState() => _LeagueTabState();
}

class _LeagueTabState extends ConsumerState<LeagueTab> {
  String? _seasonId;

  bool _isAdmin() {
    final me = ref.watch(currentUserProvider)?.id;
    final members =
        ref.watch(membersProvider(widget.group.id)).value ?? const [];
    return members.any((m) => m.userId == me && m.isAdmin);
  }

  Future<void> _newSeason() async {
    final season = await showModalBottomSheet<LeagueSeason>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NewSeasonSheet(groupId: widget.group.id),
    );
    if (season == null || !mounted) return;
    await runGuarded(context, () async {
      final created = await ref
          .read(leagueRepositoryProvider)
          .createSeason(season);
      ref.invalidate(seasonsProvider(widget.group.id));
      setState(() => _seasonId = created.id);
    }, success: 'Saison angelegt');
  }

  @override
  Widget build(BuildContext context) {
    final seasons = ref.watch(seasonsProvider(widget.group.id));
    final admin = _isAdmin();
    return AsyncView(
      value: seasons,
      onRetry: () => ref.invalidate(seasonsProvider(widget.group.id)),
      data: (list) {
        if (list.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Noch keine Liga. Mit einer Saison-Liga sammelt ihr über Wochen '
                'Punkte für eure Platzierungen – aus Home-Game-Abenden und Online-Turnieren. '
                'Nur Punkte, kein Geld.',
              ),
              const SizedBox(height: 16),
              if (admin)
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Saison anlegen'),
                  onPressed: _newSeason,
                )
              else
                const Text('Ein Admin der Runde kann eine Saison anlegen.'),
              const SizedBox(height: 24),
              _RecentTournaments(groupId: widget.group.id),
            ],
          );
        }
        final today = DateTime.now();
        final selected = list.firstWhere(
          (s) => s.id == _seasonId,
          orElse: () => list.firstWhere(
            (s) => s.isActiveOn(today),
            orElse: () => list.first,
          ),
        );
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(standingsProvider(selected.id));
            ref.invalidate(groupTournamentsProvider(widget.group.id));
          },
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: selected.id,
                      items: [
                        for (final s in list)
                          DropdownMenuItem(value: s.id, child: Text(s.name)),
                      ],
                      onChanged: (v) => setState(() => _seasonId = v),
                    ),
                  ),
                  if (admin)
                    IconButton(
                      tooltip: 'Neue Saison',
                      icon: const Icon(Icons.add),
                      onPressed: _newSeason,
                    ),
                ],
              ),
              Text(
                '${DateFormat('d.M.y').format(selected.startsOn)} – ${DateFormat('d.M.y').format(selected.endsOn)} · '
                '${selected.formula.label}'
                '${selected.bestOf > 0 ? ' · beste ${selected.bestOf} Abende zählen' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              StandingsTable(seasonId: selected.id),
              if (admin) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Abend eintragen'),
                  onPressed: () => context.go(
                    '/groups/${widget.group.id}/league/${selected.id}/add',
                  ),
                ),
              ],
              const SizedBox(height: 24),
              _RecentTournaments(groupId: widget.group.id),
            ],
          ),
        );
      },
    );
  }
}

class StandingsTable extends ConsumerWidget {
  const StandingsTable({super.key, required this.seasonId});
  final String seasonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(standingsProvider(seasonId));
    return AsyncView(
      value: rows,
      onRetry: () => ref.invalidate(standingsProvider(seasonId)),
      data: (list) => list.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Noch keine Ergebnisse in dieser Saison.'),
            )
          : Card(
              child: Column(
                children: [
                  for (final r in list)
                    ListTile(
                      dense: true,
                      leading: SizedBox(
                        width: 44,
                        child: Text(placeLabel(r.rank)),
                      ),
                      title: Text(r.name),
                      subtitle: Text(
                        '${r.gamesPlayed} Abende · ${r.wins} Siege · Ø Platz ${r.averagePlace.toStringAsFixed(1).replaceAll('.', ',')}'
                        '${r.knockouts > 0 ? ' · ${r.knockouts} KOs' : ''}',
                      ),
                      trailing: Text(
                        '${formatPoints(r.points)} P.',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _RecentTournaments extends ConsumerWidget {
  const _RecentTournaments({required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(groupTournamentsProvider(groupId)).value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Letzte Online-Turniere',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final t in list)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.emoji_events_outlined),
            title: Text('${t['name']} · ${t['entrants']} Spieler'),
            subtitle: Text(_winner(t)),
            trailing: Text(
              DateFormat('d.M.')
                  .format(DateTime.parse('${t['finished_at']}').toLocal()),
            ),
          ),
      ],
    );
  }

  static String _winner(Map<String, dynamic> t) {
    final results = (t['tournament_results'] as List?) ?? const [];
    for (final r in results) {
      if ((r as Map)['place'] == 1) return 'Sieg: ${r['display_name']}';
    }
    return '';
  }
}

/// Formular für eine neue Saison.
class NewSeasonSheet extends StatefulWidget {
  const NewSeasonSheet({super.key, required this.groupId});
  final String groupId;

  @override
  State<NewSeasonSheet> createState() => _NewSeasonSheetState();
}

class _NewSeasonSheetState extends State<NewSeasonSheet> {
  late final _name = TextEditingController(
    text: 'Saison ${DateTime.now().year}',
  );
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late DateTime _end = DateTime(_start.year, 12, 31);
  PointsFormula _formula = PointsFormula.f1;
  int _bestOf = 0;
  bool _knockouts = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final d = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => start ? _start = d : _end = d);
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d.M.y');
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Neue Saison', style: Theme.of(context).textTheme.titleLarge),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => _pick(true),
                    child: Text('Von ${f.format(_start)}'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => _pick(false),
                    child: Text('Bis ${f.format(_end)}'),
                  ),
                ),
              ],
            ),
            const Text('Punkte'),
            RadioGroup<PointsFormula>(
              groupValue: _formula,
              onChanged: (v) => setState(() => _formula = v!),
              child: Column(
                children: [
                  for (final p in PointsFormula.values)
                    RadioListTile<PointsFormula>(
                      dense: true,
                      value: p,
                      title: Text(p.label),
                      subtitle: Text(p.hint),
                    ),
                ],
              ),
            ),
            DropdownButtonFormField<int>(
              initialValue: _bestOf,
              decoration: const InputDecoration(labelText: 'Wertung'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Alle Abende zählen')),
                DropdownMenuItem(value: 5, child: Text('Beste 5 Abende')),
                DropdownMenuItem(value: 8, child: Text('Beste 8 Abende')),
                DropdownMenuItem(value: 10, child: Text('Beste 10 Abende')),
              ],
              onChanged: (v) => setState(() => _bestOf = v ?? 0),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bonuspunkt pro Knockout (Turniere)'),
              value: _knockouts,
              onChanged: (v) => setState(() => _knockouts = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _end.isBefore(_start) || _name.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      LeagueSeason(
                        id: '',
                        groupId: widget.groupId,
                        name: _name.text.trim(),
                        startsOn: _start,
                        endsOn: _end,
                        formula: _formula,
                        bestOf: _bestOf,
                        knockoutBonus: _knockouts ? 1 : 0,
                      ),
                    ),
              child: const Text('Anlegen'),
            ),
          ],
        ),
      ),
    );
  }
}
