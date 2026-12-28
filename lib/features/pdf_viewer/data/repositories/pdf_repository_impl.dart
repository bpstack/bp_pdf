import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../../../core/result/result.dart';
import '../../domain/entities/pdf_failure.dart';
import '../../domain/entities/pdf_session.dart';
import '../../domain/repositories/pdf_repository.dart';
import '../datasources/pdfrx_data_source.dart';

/// Concrete [PdfRepository] backed by pdfrx via [PdfrxDataSource].
///
/// All exceptions are caught and mapped to typed [PdfFailure] values; the
/// domain layer never sees raw pdfrx exceptions.
class PdfRepositoryImpl implements PdfRepository {
  PdfRepositoryImpl(this._dataSource);

  final PdfrxDataSource _dataSource;

  @override
  Uint8List? get currentSourceBytes => _dataSource.sourceBytes;

  @override
  Future<void> close() => _dataSource.close();

  @override
  Future<Result<PdfSession>> openPdfFromPath(
    String path, {
    String? displayName,
    String? projectId,
  }) async {
    try {
      if (!File(path).existsSync()) {
        return Failure(PdfInvalidFile('No se encontró el archivo: $path'));
      }
      final doc = await _dataSource.openFromPath(path);
      return Success(_buildSession(
        doc,
        displayName ?? p.basename(path),
        sourcePath: path,
        projectId: projectId,
      ));
    } on Object catch (e) {
      return Failure(await _mapError(e, () => File(path).readAsBytes()));
    }
  }

  @override
  Future<Result<PdfSession>> openPdfFromBytes(
    Uint8List bytes, {
    required String displayName,
  }) async {
    try {
      final doc = await _dataSource.openFromBytes(
        bytes,
        sourceName: displayName,
      );
      return Success(_buildSession(doc, displayName));
    } on Object catch (e) {
      return Failure(await _mapError(e, () async => bytes));
    }
  }

  @override
  Future<Uint8List?> renderThumbnail({
    required int pageNumber,
    int maxPixelSize = 120,
  }) {
    return _dataSource.renderPagePng(
      pageNumber: pageNumber,
      maxPixelSize: maxPixelSize,
    );
  }

  PdfSession _buildSession(
    PdfDocument doc,
    String sourceName, {
    String? sourcePath,
    String? projectId,
  }) {
    return PdfSession(
      sourceName: sourceName,
      pageCount: doc.pages.length,
      pages: [
        for (final page in doc.pages)
          PdfPageInfo(
            pageNumber: page.pageNumber,
            widthPoints: page.width,
            heightPoints: page.height,
          ),
      ],
      sourcePath: sourcePath,
      projectId: projectId,
    );
  }

  Future<PdfFailure> _mapError(
    Object e,
    Future<Uint8List> Function() readBytes,
  ) async {
    if (e is PdfFailure) return e;
    if (e is FileSystemException) return const PdfIoError();
    // pdfrx reports every failed open as a password problem, damaged and
    // unreadable files included, so check whether it is encrypted at all.
    if (e is PdfPasswordException) {
      try {
        if (latin1.decode(await readBytes()).contains('/Encrypt')) {
          return const PdfInvalidFile(
            'El PDF está protegido con contraseña y no se puede abrir.',
          );
        }
      } on FileSystemException {
        return const PdfIoError();
      }
    }
    if (e is PdfException) {
      return const PdfInvalidFile('El archivo está dañado o no es un PDF válido.');
    }
    return PdfInvalidFile(e.toString());
  }
}
