import 'package:material_ui/material_ui.dart';

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lernen')),
      body: const Center(child: Text('Lektionen folgen.')),
    );
  }
}
