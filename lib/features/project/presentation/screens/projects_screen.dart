import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_message.dart';
import '../../domain/entities/edit_project.dart';
import '../providers/project_providers.dart';
import '../widgets/recent_documents.dart';

/// Full-screen list of recently edited documents.
/// Opens from ViewerScreen via [Navigator.push]; choosing one loads it and pops
/// back to the viewer.
class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recientes')),
      body: ref.watch(projectsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Text('No se pudo cargar la lista: ${userMessage(e)}'),
            ),
            data: (projects) => projects.isEmpty
                ? const Center(
                    child: Text(
                      'Los documentos que guardes aparecerán aquí.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: projects.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, index) {
                      final project = projects[index];
                      return RecentDocumentTile(
                        project: project,
                        onTap: () async {
                          if (await openRecentDocument(context, ref, project) &&
                              context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                        trailing: IconButton(
                          tooltip: 'Quitar de la lista',
                          icon: const Icon(Icons.close),
                          onPressed: () => _confirmDelete(context, ref, project),
                        ),
                      );
                    },
                  ),
          ),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, EditProject project) async {
    final closes = ref.read(projectsProvider.notifier).deletingCloses(project);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar de Recientes'),
        content: Text(
          'Ya no podrás seguir editando las anotaciones de "${project.name}". '
          'Tus archivos PDF no se borran.'
          '${closes ? '\n\nEs el documento abierto ahora: se cerrará.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(projectsProvider.notifier).deleteProject(project);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo quitar: ${userMessage(e)}')),
        );
      }
    }
  }
}
