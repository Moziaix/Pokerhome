import 'package:material_ui/material_ui.dart';

class BlindTimerScreen extends StatelessWidget {
  const BlindTimerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blind-Timer')),
      body: const Center(child: Text('Blind-Timer folgt.')),
    );
  }
}
