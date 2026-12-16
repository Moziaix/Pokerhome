import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'money.dart';

/// Zeigt Laden/Fehler/Daten eines AsyncValue einheitlich an.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: data,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Fehler beim Laden:\n${friendlyError(e)}',
                textAlign: TextAlign.center,
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: const Text('Nochmal versuchen'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kurze, lesbare Fehlermeldung (Postgres-Exceptions bringen die deutsche
/// Meldung aus den RPCs mit).
String friendlyError(Object e) {
  final s = e.toString();
  final m = RegExp(r'message: ([^,]+)').firstMatch(s);
  return m?.group(1) ?? s;
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Führt eine Aktion aus und zeigt Fehler als Snackbar.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e));
    return false;
  }
}

Future<String?> showTextDialog(
  BuildContext context, {
  required String title,
  String label = '',
  String initial = '',
  String confirm = 'OK',
  TextCapitalization capitalization = TextCapitalization.sentences,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: capitalization,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(confirm),
        ),
      ],
    ),
  ).then((v) => (v == null || v.isEmpty) ? null : v);
}

/// Fragt einen Betrag in Euro ab und liefert Cent.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  int? initialCents,
  bool allowZero = false,
}) {
  final controller = TextEditingController(
    text: initialCents == null
        ? ''
        : (initialCents / 100)
              .toStringAsFixed(initialCents % 100 == 0 ? 0 : 2)
              .replaceAll('.', ','),
  );
  return showDialog<int>(
    context: context,
    builder: (context) {
      String? error;
      return StatefulBuilder(
        builder: (context, setState) {
          void submit() {
            final cents = parseEuroToCents(controller.text);
            if (cents == null || (!allowZero && cents == 0)) {
              setState(() => error = 'Bitte einen gültigen Betrag eingeben');
              return;
            }
            Navigator.pop(context, cents);
          }

          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Betrag',
                suffixText: '€',
                errorText: error,
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Abbrechen'),
              ),
              FilledButton(onPressed: submit, child: const Text('OK')),
            ],
          );
        },
      );
    },
  );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirm = 'Ja',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Betrag mit Gewinn-/Verlustfarbe.
class NetText extends StatelessWidget {
  const NetText(this.cents, {super.key, this.currency = 'EUR', this.style});

  final int cents;
  final String currency;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final color = cents > 0
        ? Colors.green.shade700
        : cents < 0
        ? Theme.of(context).colorScheme.error
        : null;
    return Text(
      formatCents(cents, currency: currency, signed: true),
      style: (style ?? const TextStyle()).copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
