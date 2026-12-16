import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../../groups/domain/models.dart';
import '../data/league_repository.dart';

/// Platzierungen eines Abends in die Liga eintragen (nur Plätze, keine Beträge).
class AddEveningScreen extends ConsumerStatefulWidget {
  const AddEveningScreen({
    super.key,
    required this.groupId,
    required this.seasonId,
  });
  final String groupId;
  final String seasonId;

  @override
  ConsumerState<AddEveningScreen> createState() => _AddEveningScreenState();
}

class _AddEveningScreenState extends ConsumerState<AddEveningScreen> {
  DateTime _date = DateTime.now();

  /// Teilnehmer in Platzreihenfolge (Index 0 = Sieger).
  List<Member>? _order;
  final _absent = <String>{};

  Future<void> _save() async {
    final order = [
      for (final m in _order!)
        if (!_absent.contains(m.id)) m.id,
    ];
    final ok = await runGuarded(context, () async {
      await ref
          .read(leagueRepositoryProvider)
          .addEvening(seasonId: widget.seasonId, playedOn: _date, order: order);
      ref.invalidate(standingsProvider(widget.seasonId));
    }, success: 'Abend eingetragen');
    if (ok && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(membersProvider(widget.groupId));
    final playing = _order?.where((m) => !_absent.contains(m.id)).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Abend eintragen')),
      body: AsyncView(
        value: members,
        onRetry: () => ref.invalidate(membersProvider(widget.groupId)),
        data: (list) {
          final order = _order ??= [...list];
          var place = 0;
          return Column(
            children: [
              ListTile(
                leading: const Icon(Icons.event),
                title: Text(DateFormat('EEEE, d. MMMM y', 'de').format(_date)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setState(() => _date = d);
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Zieh die Spieler in die Reihenfolge, in der sie ausgeschieden sind '
                  '(oben = Sieger). Wer nicht da war, abhaken.',
                ),
              ),
              Expanded(
                child: ReorderableListView(
                  onReorderItem: (a, b) =>
                      setState(() => order.insert(b, order.removeAt(a))),
                  children: [
                    for (final m in order)
                      CheckboxListTile(
                        key: ValueKey(m.id),
                        value: !_absent.contains(m.id),
                        onChanged: (v) => setState(
                          () => v! ? _absent.remove(m.id) : _absent.add(m.id),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(m.displayName),
                        secondary: _absent.contains(m.id)
                            ? const Text('–')
                            : Text('${++place}.'),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: playing >= 2 ? _save : null,
                  child: Text('$playing Spieler speichern'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
