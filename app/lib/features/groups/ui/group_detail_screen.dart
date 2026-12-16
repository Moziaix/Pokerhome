import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/supabase.dart';
import '../../../core/widgets.dart';
import '../../home_game/ui/sessions_tab.dart';
import '../../home_game/ui/settlements_tab.dart';
import '../../leagues/ui/league_tab.dart';
import '../../stats/ui/stats_tab.dart';
import '../data/groups_repository.dart';
import '../domain/models.dart';
import 'members_tab.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  void _shareInvite(BuildContext context, Group g) {
    SharePlus.instance.share(
      ShareParams(
        text:
            'Komm in unsere Pokerrunde „${g.name}“ in PokerHome! '
            'Einladungscode: ${g.inviteCode}',
      ),
    );
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'Runde verlassen?',
      message: 'Deine bisherigen Abende bleiben in der Runde erhalten.',
      confirm: 'Verlassen',
    );
    if (!ok || !context.mounted) return;
    final userId = ref.read(currentUserProvider)!.id;
    final done = await runGuarded(
      context,
      () => ref.read(groupsRepositoryProvider).leave(groupId, userId),
    );
    if (done && context.mounted) {
      ref.invalidate(myGroupsProvider);
      context.go('/groups');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(groupProvider(groupId));
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(group.value?.name ?? ''),
          actions: [
            if (group.value != null)
              PopupMenuButton<String>(
                onSelected: (v) {
                  final g = group.value!;
                  switch (v) {
                    case 'share':
                      _shareInvite(context, g);
                    case 'copy':
                      Clipboard.setData(ClipboardData(text: g.inviteCode));
                      showSnack(context, 'Code ${g.inviteCode} kopiert');
                    case 'leave':
                      _leave(context, ref);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'share',
                    child: Text('Freunde einladen'),
                  ),
                  PopupMenuItem(value: 'copy', child: Text('Code kopieren')),
                  PopupMenuItem(value: 'leave', child: Text('Runde verlassen')),
                ],
              ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Abende'),
              Tab(text: 'Offen'),
              Tab(text: 'Statistik'),
              Tab(text: 'Liga'),
              Tab(text: 'Mitglieder'),
            ],
          ),
        ),
        body: AsyncView(
          value: group,
          onRetry: () => ref.invalidate(groupProvider(groupId)),
          data: (g) => TabBarView(
            children: [
              SessionsTab(group: g),
              SettlementsTab(group: g),
              StatsTab(group: g),
              LeagueTab(group: g),
              MembersTab(group: g),
            ],
          ),
        ),
      ),
    );
  }
}
