import 'package:material_ui/material_ui.dart';

import '../domain/format.dart';

/// Eine Spielkarte. Ohne [card] wird die Rückseite gezeigt.
class PlayingCard extends StatelessWidget {
  const PlayingCard({super.key, this.card, this.size = 1, this.dimmed = false});

  final String? card;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = 40 * size;
    final c = card;
    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: Container(
        width: width,
        height: width * 1.4,
        margin: EdgeInsets.all(2 * size),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c == null ? scheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(6 * size),
          border: Border.all(color: Colors.black26),
          boxShadow: const [BoxShadow(blurRadius: 2, color: Colors.black26)],
        ),
        child: c == null
            ? null
            : Text(
                cardLabel(c),
                semanticsLabel: c,
                style: TextStyle(
                  fontSize: 16 * size,
                  fontWeight: FontWeight.bold,
                  color: isRedCard(c) ? Colors.red.shade700 : Colors.black87,
                ),
              ),
      ),
    );
  }
}

/// Platzhalter für eine noch nicht ausgeteilte Boardkarte.
class EmptyCardSlot extends StatelessWidget {
  const EmptyCardSlot({super.key, this.size = 1});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: 40 * size,
    height: 56 * size,
    margin: EdgeInsets.all(2 * size),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6 * size),
      border: Border.all(color: Colors.white24),
    ),
  );
}
