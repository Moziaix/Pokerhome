import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/supabase.dart';
import '../../auth/data/auth_repository.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final name = user?.userMetadata?['display_name'] as String?;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(name ?? 'Spieler'),
            subtitle: Text(user?.email ?? ''),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Abmelden'),
            onTap: () => ref.read(authRepositoryProvider).signOut(),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Die App wickelt kein Geld ab und veranstaltet kein Glücksspiel. '
              'Private Spielrunden liegen in der Verantwortung der Teilnehmer.',
            ),
          ),
        ],
      ),
    );
  }
}
