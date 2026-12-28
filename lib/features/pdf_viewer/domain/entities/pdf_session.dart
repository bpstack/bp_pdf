/// Lightweight reference to an open PDF document in a session.
///
/// Holds identifying metadata (name, page count) and the resolved page
/// metadata. The actual document bytes/lifecycle live in the data layer.
///
/// [sourcePath] is the filesystem path used to open the document, or `null`
/// when it was opened from memory (Android SAF). [projectId] is set once the
/// document is a saved project, so that saving again overwrites it.
class PdfSession {
  const PdfSession({
    required this.sourceName,
    required this.pageCount,
    required this.pages,
    this.sourcePath,
    this.projectId,
  });

  final String sourceName;
  final int pageCount;
  final List<PdfPageInfo> pages;

  /// Absolute filesystem path of the opened file, or `null`.
  final String? sourcePath;

  /// Project UUID if this session was opened from a saved project.
  final String? projectId;

  /// The same document, now saved as project [id].
  PdfSession withProjectId(String id) => PdfSession(
        sourceName: sourceName,
        pageCount: pageCount,
        pages: pages,
        sourcePath: sourcePath,
        projectId: id,
      );
}

class PdfPageInfo {
  const PdfPageInfo({
    required this.pageNumber,
    required this.widthPoints,
    required this.heightPoints,
  });

  final int pageNumber;
  final double widthPoints;
  final double heightPoints;
}
