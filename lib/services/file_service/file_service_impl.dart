import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as fs;

import 'file_service.dart';

/// [FileService] with the system's file dialog.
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
