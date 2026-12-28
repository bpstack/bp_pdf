import 'dart:typed_data';

import 'package:bp_pdf/services/file_service/file_service.dart';

/// Test double for [FileService] that returns a pre-set [PickedFile].
class FixedFileService implements FileService {
  FixedFileService(this.file, {this.image});
  final PickedFile? file;
  final Uint8List? image;

  @override
  Future<PickedFile?> pickPdf() async => file;

  @override
  Future<Uint8List?> pickImage() async => image;
}
