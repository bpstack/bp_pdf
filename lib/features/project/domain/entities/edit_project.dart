/// A recently edited document: where its PDF is plus its editable annotations.
///
/// All paths are absolute filesystem paths.
class EditProject {
  const EditProject({
    required this.id,
    required this.name,
    required this.savedAt,
    required this.pageCount,
    required this.pdfPath,
    required this.projectJsonPath,
    this.ownsPdf = false,
    this.isAvailable = true,
    this.savedPath,
  });

  final String id;
  final String name;
  final DateTime savedAt;
  final int pageCount;

  /// The PDF to open: the user's original file, or the app's own copy when
  /// [ownsPdf] (Android gives no path; projects saved by v1.0.0 have one too).
  final String pdfPath;

  /// Absolute path to the JSON (metadata + annotations).
  final String projectJsonPath;

  /// Whether [pdfPath] is a copy that goes away with this entry.
  final bool ownsPdf;

  /// `false` when the PDF is no longer at [pdfPath].
  final bool isAvailable;

  /// The annotated PDF written from this entry, or `null` if there is none or
  /// it has changed since (so it no longer matches these annotations).
  final String? savedPath;
}
