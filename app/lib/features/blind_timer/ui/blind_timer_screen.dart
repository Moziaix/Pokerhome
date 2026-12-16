import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/blind_structure.dart';
import '../state/timer_controller.dart';

class BlindTimerScreen extends ConsumerWidget {
  const BlindTimerScreen({super.key});

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  Future<void> _pickStructure(BuildContext context, WidgetRef ref) async {
    final picked = await showModalBottomSheet<BlindStructure>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _StructurePicker(),
    );
    if (picked != null) {
      ref.read(blindTimerProvider.notifier).selectStructure(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(blindTimerProvider);
    final ctrl = ref.read(blindTimerProvider.notifier);
    final theme = Theme.of(context);
    final level = t.level;
    final progress =
        1 -
        t.remaining.inMilliseconds /
            level.duration.inMilliseconds.clamp(1, 1 << 31);
    final realLevelNo = t.structure.levels
        .take(t.levelIndex + 1)
        .where((l) => !l.isBreak)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Blind-Timer · ${t.structure.name}'),
        actions: [
          IconButton(
            tooltip: 'Struktur wählen',
            icon: const Icon(Icons.tune),
            onPressed: () => _pickStructure(context, ref),
          ),
          IconButton(
            tooltip: 'Zurücksetzen',
            icon: const Icon(Icons.restart_alt),
            onPressed: ctrl.reset,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        level.isBreak ? 'PAUSE' : 'Level $realLevelNo',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        child: Text(
                          _fmt(t.remaining),
                          style: theme.textTheme.displayLarge?.copyWith(
                            fontSize: 96,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: t.remaining.inSeconds <= 60 && t.running
                                ? theme.colorScheme.error
                                : null,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 8,
                        ),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (!level.isBreak)
                        FittedBox(
                          child: Text(
                            '${level.small} / ${level.big}',
                            style: theme.textTheme.displayMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      if (level.ante > 0)
                        Text(
                          'Ante ${level.ante}',
                          style: theme.textTheme.titleMedium,
                        ),
                      const SizedBox(height: 16),
                      Text(
                        t.nextBlinds == null
                            ? 'Letztes Level'
                            : 'Danach: ${t.nextBlinds!.label}'
                                  '${t.nextLevel?.isBreak == true ? '  (vorher Pause)' : ''}',
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Level zurück',
                    icon: const Icon(Icons.skip_previous),
                    onPressed: t.levelIndex == 0 ? null : ctrl.previous,
                  ),
                  IconButton(
                    tooltip: '1 Minute weniger',
                    icon: const Icon(Icons.remove),
                    onPressed: ctrl.subtractMinute,
                  ),
                  FloatingActionButton.large(
                    heroTag: 'timer-fab',
                    onPressed: ctrl.toggle,
                    child: Icon(t.running ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    tooltip: '1 Minute mehr',
                    icon: const Icon(Icons.add),
                    onPressed: ctrl.addMinute,
                  ),
                  IconButton(
                    tooltip: 'Nächstes Level',
                    icon: const Icon(Icons.skip_next),
                    onPressed: t.isLastLevel ? null : ctrl.next,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 72,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: t.structure.levels.length,
                itemBuilder: (context, i) {
                  final l = t.structure.levels[i];
                  final current = i == t.levelIndex;
                  return Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      selected: current,
                      label: Text(l.isBreak ? 'Pause' : '${l.small}/${l.big}'),
                      onSelected: (_) => ctrl.jumpTo(i),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StructurePicker extends StatefulWidget {
  const _StructurePicker();

  @override
  State<_StructurePicker> createState() => _StructurePickerState();
}

class _StructurePickerState extends State<_StructurePicker> {
  int _selected = 1;
  late int _minutes = _defaultMinutes(_selected);

  int _defaultMinutes(int i) =>
      presetStructures[i].levels.firstWhere((l) => !l.isBreak).minutes;

  @override
  Widget build(BuildContext context) {
    final structure = presetStructures[_selected].withLevelMinutes(_minutes);
    final total = structure.totalDuration;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Struktur', style: Theme.of(context).textTheme.titleLarge),
            RadioGroup<int>(
              groupValue: _selected,
              onChanged: (v) => setState(() {
                _selected = v!;
                _minutes = _defaultMinutes(v);
              }),
              child: Column(
                children: [
                  for (final (i, s) in presetStructures.indexed)
                    RadioListTile<int>(
                      value: i,
                      title: Text(s.name),
                      subtitle: Text(s.description),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text('Level-Dauer: $_minutes Minuten'),
            Slider(
              min: 5,
              max: 30,
              divisions: 25,
              value: _minutes.toDouble(),
              label: '$_minutes',
              onChanged: (v) => setState(() => _minutes = v.round()),
            ),
            Text(
              'Alle Level zusammen: ${total.inHours} Std. ${total.inMinutes.remainder(60)} Min.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, structure),
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
  }
}
