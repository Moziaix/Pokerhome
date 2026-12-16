import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money.dart';
import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../../groups/data/groups_repository.dart';
import '../data/home_game_repository.dart';

class NewSessionScreen extends ConsumerStatefulWidget {
  const NewSessionScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<NewSessionScreen> createState() => _NewSessionScreenState();
}

class _NewSessionScreenState extends ConsumerState<NewSessionScreen> {
  final _title = TextEditingController(text: 'Pokerabend');
  final _buyIn = TextEditingController(text: '20');
  DateTime _date = DateTime.now();
  final Set<String> _selected = {};
  bool _initialized = false;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _buyIn.dispose();
    super.dispose();
  }

  Future<void> _addGuest() async {
    final name = await showTextDialog(
      context,
      title: 'Gast hinzufügen',
      label: 'Name',
      confirm: 'Hinzufügen',
      capitalization: TextCapitalization.words,
    );
    if (name == null || !mounted) return;
    await runGuarded(context, () async {
      final m = await ref
          .read(groupsRepositoryProvider)
          .addGuest(widget.groupId, name);
      ref.invalidate(membersProvider(widget.groupId));
      setState(() => _selected.add(m.id));
    });
  }

  Future<void> _start() async {
    final cents = parseEuroToCents(_buyIn.text);
    if (cents == null || cents == 0) {
      showSnack(context, 'Bitte einen gültigen Buy-in eingeben');
      return;
    }
    if (_selected.length < 2) {
      showSnack(context, 'Mindestens zwei Spieler auswählen');
      return;
    }
    setState(() => _busy = true);
    String? sessionId;
    await runGuarded(context, () async {
      sessionId = await ref
          .read(homeGameRepositoryProvider)
          .createSession(
            groupId: widget.groupId,
            title: _title.text.trim().isEmpty
                ? 'Pokerabend'
                : _title.text.trim(),
            playedOn: _date,
            defaultBuyInCents: cents,
            memberIds: _selected.toList(),
          );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (sessionId != null) {
      ref.invalidate(sessionsProvider(widget.groupId));
      context.pushReplacement('/groups/${widget.groupId}/sessions/$sessionId');
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(membersProvider(widget.groupId));
    final userId = ref.watch(currentUserProvider)?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Neuer Abend')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: Text('Abend starten (${_selected.length} Spieler)'),
          ),
        ),
      ),
      body: AsyncView(
        value: members,
        data: (list) {
          if (!_initialized) {
            _initialized = true;
            final me = list.where((m) => m.userId == userId);
            _selected.addAll(me.map((m) => m.id));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Titel'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _buyIn,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Buy-in',
                        suffixText: '€',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today),
                      label: Text(
                        DateFormat('d. M. yyyy', 'de_AT').format(_date),
                      ),
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now().add(const Duration(days: 1)),
                        );
                        if (d != null) setState(() => _date = d);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Text(
                    'Wer spielt mit?',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _addGuest,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Gast'),
                  ),
                ],
              ),
              for (final m in list)
                CheckboxListTile(
                  value: _selected.contains(m.id),
                  title: Text(m.displayName),
                  subtitle: m.isGuest ? const Text('Gast') : null,
                  onChanged: (v) => setState(
                    () => v! ? _selected.add(m.id) : _selected.remove(m.id),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
