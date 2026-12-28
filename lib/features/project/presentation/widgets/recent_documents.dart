import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../core/errors/user_message.dart';
import '../../../annotation/presentation/providers/annotation_providers.dart';
import '../../../export/presentation/providers/export_providers.dart';
import '../../domain/entities/edit_project.dart';
import '../providers/project_providers.dart';
import 'unsaved_changes_dialog.dart';

/// Opens [project] where it was left. Returns `false` if it was not opened.
Future<bool> openRecentDocument(
    BuildContext context, WidgetRef ref, EditProject project) async {
  if (!await confirmUnsavedChanges(context, ref)) return false;
  if (!context.mounted) return false;
  return restoreDocument(context, ref, project);
}

/// [openRecentDocument] without asking about unsaved changes.
Future<bool> restoreDocument(
    BuildContext context, WidgetRef ref, EditProject project) async {
  try {
    if (!await ref.read(projectsProvider.notifier).openProject(project)) {
      return false;
    }
    // "Guardar" goes on updating the file it was saved to.
    final savedPath = project.savedPath;
    if (savedPath != null) {
      ref.read(savedFileProvider.notifier).set(
          (path: savedPath, annotations: ref.read(annotationsProvider)));
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir: ${userMessage(e)}')),
      );
    }
    return false;
  }
}

/// One recently edited document: name, date and where it is.
class RecentDocumentTile extends StatelessWidget {
  const RecentDocumentTile({
    super.key,
    required this.project,
    required this.onTap,
    this.trailing,
  });

  final EditProject project;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The file the user saved is the one they will recognise.
    final savedPath = project.savedPath;
    final name = savedPath == null ? project.name : p.basename(savedPath);
    final where = !project.isAvailable
        ? 'No se encuentra en ${project.pdfPath}'
        : savedPath != null
            ? p.dirname(savedPath)
            : project.ownsPdf
                ? '${project.pageCount} pág.'
                : p.dirname(project.pdfPath);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          Icons.picture_as_pdf,
          size: 32,
          color: project.isAvailable ? scheme.primary : scheme.outline,
        ),
        title:
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${_formatDate(project.savedAt)}  •  $where',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: trailing,
      ),
    );
  }

  static String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year}  '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
