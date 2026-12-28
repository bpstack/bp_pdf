import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as fs;

/// Cross-platform abstraction for picking a file.
///
/// Implementations live in `data/` and depend on `file_selector`.
/// The domain does NOT import this interface directly — it goes through
/// the use case which calls [pickPdf].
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

class FileServiceImpl implements FileService {
  const FileServiceImpl();

  @override
  Future<PickedFile?> pickPdf() async {
    final fs.XFile? file = await fs.openFile(
      acceptedTypeGroups: const <fs.XTypeGroup>[
        fs.XTypeGroup(label: 'PDF', extensions: <String>['pdf'], mimeTypes: <String>['application/pdf']),
      ],
      confirmButtonText: 'Abrir',
    );
    if (file == null) return null;

    final String displayName = file.name.isNotEmpty ? file.name : 'documento.pdf';
    final String? path = file.path.isNotEmpty ? file.path : null;

    // Opened from disk: loading it here too would only cost time and memory.
    if (path != null && File(path).existsSync()) {
      return PickedFile(displayName: displayName, path: path);
    }
    return PickedFile(displayName: displayName, bytes: await file.readAsBytes());
  }

  @override
  Future<Uint8List?> pickImage() async {
    final file = await fs.openFile(
      acceptedTypeGroups: const <fs.XTypeGroup>[
        fs.XTypeGroup(
          label: 'Imágenes',
          extensions: <String>['png', 'jpg', 'jpeg'],
          mimeTypes: <String>['image/png', 'image/jpeg'],
        ),
      ],
      confirmButtonText: 'Abrir',
    );
    return file?.readAsBytes();
  }
}
