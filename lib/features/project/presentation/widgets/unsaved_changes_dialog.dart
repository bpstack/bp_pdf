import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_message.dart';
import '../../../../core/utils/platform.dart';
import '../../../annotation/presentation/providers/annotation_providers.dart';
import '../../../export/presentation/providers/export_providers.dart';
import '../../../export/presentation/save_pdf.dart';
import '../providers/project_providers.dart';

enum _Choice { cancel, discard, save }

/// Asks what to do with unsaved annotations before they are lost.
/// Returns `true` when it is safe to continue.
Future<bool> confirmUnsavedChanges(BuildContext context, WidgetRef ref) async {
  // A save may be finishing right now; asking meanwhile would be wrong.
  await ref.read(exportProvider.notifier).whenIdle();
  if (!context.mounted) return false;
  if (!ref.read(hasUnsavedChangesProvider)) return true;

  final choice = await showDialog<_Choice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cambios sin guardar'),
      content: const Text(
        '¿Quieres guardar los cambios de este documento antes de continuar?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, _Choice.cancel),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _Choice.discard),
          child: const Text('Descartar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, _Choice.save),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );

  switch (choice) {
    case _Choice.discard:
      return true;
    case _Choice.save:
      try {
        if (isMobilePlatform) {
          // Sharing does not guarantee a stored file; the project does.
          await ref.read(projectsProvider.notifier).saveCurrentSession();
          return true;
        }
        return context.mounted && await savePdf(context, ref);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al guardar: ${userMessage(e)}')),
          );
        }
        return false;
      }
    case _Choice.cancel || null:
      return false;
  }
}
