import 'package:material_ui/material_ui.dart';

class SetupMissingScreen extends StatelessWidget {
  const SetupMissingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Supabase ist nicht konfiguriert.\n\n'
            'Starte die App mit\n'
            'flutter run --dart-define-from-file=env.json\n\n'
            '(Vorlage: env.example.json, Anleitung im README).',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
