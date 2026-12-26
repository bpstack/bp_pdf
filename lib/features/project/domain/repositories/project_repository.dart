import 'dart:typed_data';

import '../entities/edit_project.dart';

/// Persistence contract for editing projects.
///
/// A project = where the PDF is + a JSON snapshot of the annotations. Only when
/// there is no path to go back to (Android SAF) is the PDF copied.
abstract class ProjectRepository {
  /// Create or overwrite a project.
  ///
  /// The PDF is either referenced by [pdfSourcePath] (desktop) or copied from
  /// [pdfBytes] (Android SAF, where no path exists). For a
  /// new project exactly one of the two must be provided.
  ///
  /// If [existingProjectId] is given the project is overwritten; a PDF already
  /// copied is not copied again. [savedPath] is the annotated PDF just written.
  Future<EditProject> saveProject({
    String? pdfSourcePath,
    Uint8List? pdfBytes,
    required String pdfName,
    required int pageCount,
    required String annotationsJson,
    String? existingProjectId,
    String? savedPath,
  });

  /// Return all saved projects ordered by [EditProject.savedAt] descending.
  Future<List<EditProject>> listProjects();

  /// Load a single project, or `null` if it no longer exists on disk.
  Future<EditProject?> loadProject(String id);

  /// Permanently delete a project. The user's own PDFs are never touched.
  Future<void> deleteProject(String id);
}
