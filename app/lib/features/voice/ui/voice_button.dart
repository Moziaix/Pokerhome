import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../state/voice_controller.dart';

/// Sprachchat-Knöpfe für die App-Leiste am Tisch.
class VoiceButtons extends ConsumerWidget {
  const VoiceButtons({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(voiceProvider.select((s) => s.error), (_, error) {
      if (error != null) {
        showSnack(context, error);
        ref.read(voiceProvider.notifier).clearError();
      }
    });
    final v = ref.watch(voiceProvider);
    final ctrl = ref.read(voiceProvider.notifier);
    return switch (v.status) {
      VoiceStatus.off => IconButton(
        tooltip: 'Sprachchat beitreten',
        icon: const Icon(Icons.headset_mic_outlined),
        onPressed: ctrl.join,
      ),
      VoiceStatus.connecting => const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      VoiceStatus.on => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: v.micOn ? 'Mikrofon aus' : 'Mikrofon an',
            isSelected: v.micOn,
            icon: const Icon(Icons.mic_off),
            selectedIcon: const Icon(Icons.mic),
            onPressed: ctrl.toggleMic,
          ),
          IconButton(
            tooltip: 'Sprachchat verlassen',
            icon: const Icon(Icons.headset_off_outlined),
            onPressed: ctrl.leave,
          ),
        ],
      ),
    };
  }
}
