import 'dart:typed_data';

/// Asks the user for a file. No dependency on the plugin that does it, so that
/// the domain can use it.
abstract class FileService {
  /// Shows a system file picker filtered for PDF documents.
  ///
  /// Returns the chosen file, or `null` if the user cancelled the dialog.
  Future<PickedFile?> pickPdf();

  /// Same for a PNG or JPG picture. Returns its content, or `null` if the user
  /// cancelled the dialog.
  Future<Uint8List?> pickImage();
}

/// A file picked by the user: its [path], or its [bytes] when it has none.
class PickedFile {
  const PickedFile({required this.displayName, this.path, this.bytes})
      : assert(path != null || bytes != null);

  final Uint8List? bytes;
  final String displayName;

  /// Real filesystem path when available (desktop). May be `null` on
  /// platforms that hand back a content URI (Android).
  final String? path;
}
