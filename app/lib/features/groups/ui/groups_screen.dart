import 'package:material_ui/material_ui.dart';

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meine Runden')),
      body: const Center(child: Text('Freundesgruppen folgen.')),
    );
  }
}
