import 'dart:typed_data';

/// Sends a finished PDF to the system's print dialog.
abstract class PdfPrinter {
  /// Returns `false` if the user cancelled.
  Future<bool> print({required Uint8List bytes, required String name});
}
