import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pdf_session_provider.dart';

/// Returns PNG bytes for the given page thumbnail, or `null` if out of range /
/// no document is open.
final thumbnailProvider = FutureProvider.family<Uint8List?, int>((ref, pageNumber) async {
  // The repository is a singleton, so on its own it would keep serving the
  // previous document's thumbnails. `pages` changes identity with each opened
  // document, but not when a save merely attaches a projectId to the session.
  final pages = ref.watch(pdfSessionProvider.select((s) => s?.pages));
  if (pages == null) return null;
  return ref
      .watch(pdfRepositoryProvider)
      .renderThumbnail(pageNumber: pageNumber, maxPixelSize: 120);
});
