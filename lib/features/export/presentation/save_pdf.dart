import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/user_message.dart';
import 'providers/export_providers.dart';

/// Saves (or shares, on mobile) the document and reports any problem.
/// Returns `true` only if it is really saved.
Future<bool> savePdf(BuildContext context, WidgetRef ref,
    {bool saveAs = false}) async {
  while (true) {
    if (!await ref.read(exportProvider.notifier).save(saveAs: saveAs)) {
      return false;
    }
    final error = ref.read(exportProvider).error;
    if (error == null) return true;
    if (!context.mounted) return false;
    // Dialogs, not snack bars: missing this message means losing work.
    final isOriginal = error is OverwriteOriginalError;
    final retry = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isOriginal ? 'Elige otro nombre' : 'No se ha guardado'),
        content: Text(isOriginal
            ? 'Ese es el PDF original que estás editando y BP PDF nunca lo '
                'modifica. Guarda tus cambios con otro nombre.'
            : userMessage(error)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isOriginal ? 'Elegir nombre' : 'Reintentar'),
          ),
        ],
      ),
    );
    if (retry != true || !context.mounted) return false;
  }
}
