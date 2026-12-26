import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

/// Opens a PDF held in memory. Use it instead of [PdfDocument.openData].
///
/// Above 1 MB `openData` makes pdfium ask Dart for each block, and pdfrx_engine
/// 0.4.2 can lose the wake-up between both threads: the document then never
/// opens and every later pdfium call hangs. Handing over the whole file at once
/// avoids that path.
Future<PdfDocument> openPdfBytes(
  Uint8List bytes, {
  required String sourceName,
  PdfPasswordProvider? passwordProvider,
}) =>
    PdfDocument.openCustom(
      read: (buffer, position, size) {
        buffer.setRange(0, size, bytes, position);
        return size;
      },
      fileSize: bytes.length,
      maxSizeToCacheOnMemory: bytes.length,
      sourceName: sourceName,
      passwordProvider: passwordProvider,
    );
