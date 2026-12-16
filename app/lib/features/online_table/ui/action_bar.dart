import 'package:material_ui/material_ui.dart';

import '../domain/bet_sizing.dart';
import '../domain/format.dart';
import '../domain/models.dart';

/// Aktionsleiste, wenn ich am Zug bin: Fold, Check/Call, Bet/Raise mit Schnellwahl.
class ActionBar extends StatefulWidget {
  const ActionBar({
    super.key,
    required this.legal,
    required this.pot,
    required this.myBet,
    required this.onAction,
  });

  final LegalActions legal;
  final int pot;
  final int myBet;
  final void Function(PlayerAction action) onAction;

  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  late int _amount = widget.legal.minRaiseTo;

  @override
  void didUpdateWidget(ActionBar old) {
    super.didUpdateWidget(old);
    if (old.legal.minRaiseTo != widget.legal.minRaiseTo ||
        old.legal.maxRaiseTo != widget.legal.maxRaiseTo) {
      _amount = widget.legal.minRaiseTo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final legal = widget.legal;
    final presets = betPresets(legal, pot: widget.pot, myBet: widget.myBet);
    final raiseLabel = _amount >= legal.maxRaiseTo
        ? 'All-in ${formatChips(legal.maxRaiseTo)}'
        : '${legal.isBet ? 'Setzen' : 'Erhöhen auf'} ${formatChips(_amount)}';

    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (legal.canRaise && legal.maxRaiseTo > legal.minRaiseTo) ...[
              Wrap(
                spacing: 6,
                children: [
                  for (final p in presets)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: _amount == p.amount,
                      onSelected: (_) => setState(() => _amount = p.amount),
                    ),
                ],
              ),
              Slider(
                min: legal.minRaiseTo.toDouble(),
                max: legal.maxRaiseTo.toDouble(),
                value: _amount
                    .clamp(legal.minRaiseTo, legal.maxRaiseTo)
                    .toDouble(),
                onChanged: (v) => setState(() => _amount = v.round()),
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        widget.onAction(const PlayerAction(ActionType.fold)),
                    child: const Text('Fold'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => widget.onAction(
                      legal.canCheck
                          ? const PlayerAction(ActionType.check)
                          : PlayerAction(ActionType.call),
                    ),
                    child: Text(
                      legal.canCheck
                          ? 'Check'
                          : 'Call ${formatChips(legal.callAmount)}',
                    ),
                  ),
                ),
                if (legal.canRaise) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          widget.onAction(actionForAmount(legal, _amount)),
                      child: Text(raiseLabel, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
