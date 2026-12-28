import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../features/annotation/domain/entities/annotation.dart';
import '../../../../features/annotation/presentation/providers/annotation_providers.dart';
import '../../../../features/pdf_viewer/domain/entities/pdf_session.dart';
import '../../../../features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import '../../../../features/pdf_viewer/presentation/providers/viewer_state_providers.dart';
import '../../data/repositories/project_repository_impl.dart';
import '../../domain/entities/edit_project.dart';
import '../../domain/repositories/project_repository.dart';
import '../../domain/usecases/delete_project.dart';
import '../../domain/usecases/list_projects.dart';
import '../../domain/usecases/save_project.dart';

final projectRepositoryProvider = Provider<ProjectRepository>(
  (_) => ProjectRepositoryImpl(),
);

final saveProjectUseCaseProvider = Provider<SaveProject>(
  (ref) => SaveProject(ref.watch(projectRepositoryProvider)),
);
final listProjectsUseCaseProvider = Provider<ListProjects>(
  (ref) => ListProjects(ref.watch(projectRepositoryProvider)),
);
final deleteProjectUseCaseProvider = Provider<DeleteProject>(
  (ref) => DeleteProject(ref.watch(projectRepositoryProvider)),
);

// ---------------------------------------------------------------------------
// Project list notifier
// ---------------------------------------------------------------------------

class ProjectsNotifier extends AsyncNotifier<List<EditProject>> {
  bool _opening = false;

  @override
  Future<List<EditProject>> build() => ref.read(listProjectsUseCaseProvider)();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(ref.read(listProjectsUseCaseProvider).call);
  }

  /// Save the current session as a new project (or overwrite if it was opened
  /// from one). Returns the saved project, or throws on failure.
  /// [savedPath] is the annotated PDF just written, if any, and [written] what
  /// it contains: the annotations may have changed while it was being made.
  Future<EditProject> saveCurrentSession({
    String? savedPath,
    AnnotationSnapshot? written,
  }) async {
    final session = ref.read(pdfSessionProvider);
    if (session == null) throw StateError('No hay ningún documento abierto.');

    final sourcePath = session.sourcePath;
    // On Android SAF there is no filesystem path; fall back to the in-memory
    // bytes held by the PDF repository so the PDF can still be copied (B7).
    final pdfBytes = sourcePath == null
        ? ref.read(pdfRepositoryProvider).currentSourceBytes
        : null;
    if (sourcePath == null && pdfBytes == null && session.projectId == null) {
      throw StateError(
        'No se puede guardar: no hay datos del PDF disponibles.',
      );
    }

    final snapshot =
        written ?? ref.read(annotationsProvider.notifier).snapshot();

    final project = await ref.read(saveProjectUseCaseProvider).call(
          pdfSourcePath: sourcePath,
          pdfBytes: pdfBytes,
          pdfName: session.sourceName,
          pageCount: session.pageCount,
          annotationsJson: snapshot.json,
          existingProjectId: session.projectId,
          savedPath: savedPath,
        );

    ref.read(savedAnnotationsProvider.notifier).set(snapshot.annotations);

    // Update session with projectId so subsequent saves overwrite.
    if (session.projectId == null) {
      ref.read(pdfSessionProvider.notifier).set(
            _withProjectId(session, project.id),
          );
    }

    await refresh();
    return project;
  }

  /// The entry whose annotated PDF is the file at [path], if any. Opening it
  /// instead of the flat file keeps the annotations editable.
  Future<EditProject?> findBySavedPath(String path) async {
    final all = await ref.read(listProjectsUseCaseProvider)();
    return all
        .where((e) =>
            e.isAvailable && e.savedPath != null && p.equals(e.savedPath!, path))
        .firstOrNull;
  }

  /// Restore a saved project: open its PDF, load annotations, update state.
  /// Returns `false` if another one was already being opened.
  Future<bool> openProject(EditProject project) async {
    if (_opening) return false;
    _opening = true;
    try {
      await _openProject(project);
      return true;
    } finally {
      _opening = false;
    }
  }

  Future<void> _openProject(EditProject project) async {
    if (!File(project.pdfPath).existsSync()) {
      throw StateError('No se encuentra ${project.pdfPath}. '
          'Puede que lo hayas movido o borrado.');
    }
    // Read annotation data from the project JSON
    final raw =
        jsonDecode(File(project.projectJsonPath).readAsStringSync()) as Map;
    final annotationsArray = raw['annotations'] as List<dynamic>;
    // Validate before touching the open document: a corrupt project must not
    // replace the current session.
    for (final a in annotationsArray) {
      Annotation.fromJson(Map<String, dynamic>.from(a as Map));
    }
    final annotationsJsonStr =
        jsonEncode({'version': 1, 'annotations': annotationsArray});

    final result = await ref.read(pdfRepositoryProvider).openPdfFromPath(
          project.pdfPath,
          displayName: project.name,
          projectId: project.id,
        );

    result.when(
      success: (session) {
        // Reset annotation state before loading saved data
        ref.read(annotationsProvider.notifier).clearAll();
        ref.read(annotationStoreProvider).loadFromJson(annotationsJsonStr);
        ref.read(annotationsProvider.notifier).restoreFromStore();
        ref.read(pdfSessionProvider.notifier).set(session);
        ref.read(currentPageProvider.notifier).set(1);
        ref.read(currentZoomProvider.notifier).set(0);
        ref.read(annotationToolProvider.notifier).reset();
        ref.read(selectedAnnotationProvider.notifier).clear();
      },
      failure: (e) => throw e,
    );
  }

  /// Whether deleting [project] has to close the open document: it is working
  /// on the copy that goes away with the entry (and Windows cannot delete a
  /// file in use).
  bool deletingCloses(EditProject project) =>
      project.ownsPdf && ref.read(pdfSessionProvider)?.projectId == project.id;

  /// Removes an entry from the list. The user's own PDFs are never deleted.
  Future<void> deleteProject(EditProject project) async {
    if (deletingCloses(project)) {
      ref.read(pdfSessionProvider.notifier).set(null);
      ref.read(annotationsProvider.notifier).clearAll();
      ref.read(currentPageProvider.notifier).set(0);
      ref.read(currentZoomProvider.notifier).set(0);
      await ref.read(pdfRepositoryProvider).close();
    }
    await ref.read(deleteProjectUseCaseProvider).call(project.id);
    await refresh();
  }
}

final projectsProvider =
    AsyncNotifierProvider<ProjectsNotifier, List<EditProject>>(
        ProjectsNotifier.new);

// ---------------------------------------------------------------------------
// Helper: create a copy of PdfSession with a projectId
// ---------------------------------------------------------------------------

PdfSession _withProjectId(PdfSession s, String id) => PdfSession(
      sourceName: s.sourceName,
      pageCount: s.pageCount,
      pages: s.pages,
      sourcePath: s.sourcePath,
      projectId: id,
    );
