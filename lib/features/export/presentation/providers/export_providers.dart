import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../../../features/annotation/domain/entities/annotation.dart';
import '../../../../features/annotation/presentation/providers/annotation_providers.dart';
import '../../../../features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import '../../../project/presentation/providers/project_providers.dart';
import '../../data/repositories/pdf_printer_impl.dart';
import '../../data/repositories/raster_pdf_exporter.dart';
import '../../domain/repositories/pdf_printer.dart';
import '../../domain/usecases/export_to_new_pdf.dart';

/// Default DPI for rasterisation. 200 balances quality vs. file size (R6).
const int kDefaultExportDpi = 200;

/// Mobile shares the generated PDF via the OS share sheet; desktop writes it to
/// a file. Mobile has no natural "save to arbitrary path" under scoped storage.
bool get isMobilePlatform =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// The PDF file this document is being saved to, and what it contains.
typedef SavedFile = ({String path, List<Annotation> annotations});

/// `null` until the first save. Starts over with each opened document.
class SavedFileNotifier extends Notifier<SavedFile?> {
  @override
  SavedFile? build() {
    ref.watch(pdfSessionProvider.select((s) => s?.pages));
    return null;
  }

  void set(SavedFile file) => state = file;
}

final savedFileProvider =
    NotifierProvider<SavedFileNotifier, SavedFile?>(SavedFileNotifier.new);

/// Whether "Guardar" has anything to write: the PDF file on disk differs from
/// the annotations on screen (saving a project does not write the PDF).
final canSaveFileProvider = Provider<bool>((ref) => !listEquals(
      ref.watch(annotationsProvider),
      ref.watch(savedFileProvider)?.annotations ?? const <Annotation>[],
    ));

/// Picks the destination of "Guardar como". Overridable in tests.
final savePathPickerProvider =
    Provider<Future<String?> Function(String suggestedName)>(
  (ref) => (suggestedName) async => (await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PDF', extensions: ['pdf']),
        ],
      ))
          ?.path,
);

final pdfPrinterProvider = Provider<PdfPrinter>(
  (ref) => defaultTargetPlatform == TargetPlatform.windows
      ? const WindowsPdfPrinter()
      : const PluginPdfPrinter(),
);

/// Async notifier that drives saving and printing.
///
/// [state] is [AsyncLoading] while the PDF is being written,
/// [AsyncData] on success, [AsyncError] on failure.
class ExportNotifier extends AsyncNotifier<void> {
  bool _busy = false;

  /// Whether the last [save] also reached "Recientes".
  bool get addedToRecents => _addedToRecents;
  bool _addedToRecents = true;

  /// The PDF is already out: a failure here must not report it as lost.
  Future<void> _addToRecents(AnnotationSnapshot written,
      {String? savedPath}) async {
    try {
      await ref
          .read(projectsProvider.notifier)
          .saveCurrentSession(savedPath: savedPath, written: written);
      _addedToRecents = true;
    } catch (_) {
      _addedToRecents = false;
    }
  }

  @override
  void build() {}

  void _onProgress(int done, int total) =>
      state = AsyncLoading(progress: done / total);

  /// Completes when no save or print is running.
  Future<void> whenIdle() async {
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Desktop: writes the annotated PDF. The first time (or with [saveAs]) asks
  /// for the destination; afterwards it updates that same file. The original is
  /// never overwritten. Mobile: opens the share sheet. Either way the document
  /// is added to "Recientes" with its editable annotations.
  ///
  /// Returns `false` if nothing was done because the user cancelled or a save
  /// was already running; otherwise `true`, with the outcome in [state].
  Future<bool> save({bool saveAs = false, int dpi = kDefaultExportDpi}) async {
    if (_busy) return false;
    _busy = true;
    try {
      final session = ref.read(pdfSessionProvider);
      final fileName = suggestedExportName(session?.sourceName ?? '');
      // Ask for the destination BEFORE the heavy work.
      String? outputPath;
      if (!isMobilePlatform) {
        outputPath = saveAs ? null : ref.read(savedFileProvider)?.path;
        if (outputPath == null) {
          final chosen = await ref.read(savePathPickerProvider)(fileName);
          if (chosen == null) return false; // cancelled
          outputPath = await resolveExportPath(
            chosen,
            sourcePath: session?.sourcePath,
          );
        }
      }

      state = const AsyncLoading();
      final written = ref.read(annotationsProvider.notifier).snapshot();
      final annotations = written.annotations;
      final exporter = _exporterFor(annotations);

      if (outputPath == null) {
        final bytes =
            await exporter.buildBytes(dpi: dpi, onProgress: _onProgress);
        final shared =
            await Printing.sharePdf(bytes: bytes, filename: fileName);
        if (shared) await _addToRecents(written);
        state = const AsyncData(null);
        if (!shared) return false;
      } else {
        await ExportToNewPdf(exporter)(
            dpi: dpi, outputPath: outputPath, onProgress: _onProgress);
        ref
            .read(savedFileProvider.notifier)
            .set((path: outputPath, annotations: annotations));
        await _addToRecents(written, savedPath: outputPath);
        state = const AsyncData(null);
      }
      // The work now exists outside the app, so closing no longer loses it.
      ref.read(savedAnnotationsProvider.notifier).set(annotations);
    } catch (e, st) {
      state = AsyncError(e, st);
    } finally {
      _busy = false;
    }
    return true;
  }

  /// Prints the document with its annotations. Same result as [save].
  Future<bool> printDocument({int dpi = kDefaultExportDpi}) async {
    if (_busy) return false;
    _busy = true;
    state = const AsyncLoading();
    try {
      final annotations = ref.read(annotationStoreProvider).listAll();
      final bytes = await _exporterFor(annotations)
          .buildBytes(dpi: dpi, onProgress: _onProgress);
      final printed = await ref.read(pdfPrinterProvider).print(
            bytes: bytes,
            name: ref.read(pdfSessionProvider)?.sourceName ?? 'BP PDF',
          );
      state = const AsyncData(null);
      return printed;
    } catch (e, st) {
      state = AsyncError(e, st);
      return true;
    } finally {
      _busy = false;
    }
  }

  RasterPdfExporter _exporterFor(List<Annotation> annotations) {
    final doc = ref.read(pdfrxDataSourceProvider).document;
    if (doc == null) throw StateError('No hay ningún documento abierto.');
    return RasterPdfExporter(document: doc, annotations: annotations);
  }
}

/// `informe.pdf` → `informe_anotado.pdf` → `informe_anotado_2.pdf`.
String suggestedExportName(String sourceName) {
  final base =
      sourceName.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
  if (base.isEmpty) return 'documento_anotado.pdf';
  final again = RegExp(r'^(.*_anotado)(?:_?(\d+))?$').firstMatch(base);
  if (again == null) return '${base}_anotado.pdf';
  final n = int.tryParse(again.group(2) ?? '') ?? 1;
  return '${again.group(1)}_${n + 1}.pdf';
}

/// The chosen destination is the original PDF itself.
class OverwriteOriginalError extends StateError {
  OverwriteOriginalError(super.message);
}

/// Validates the path chosen in the save dialog and adds the missing `.pdf`.
/// Throws [OverwriteOriginalError] if it would overwrite the original PDF, which must
/// never be modified.
Future<String> resolveExportPath(String chosen, {String? sourcePath}) async {
  var path = chosen;
  if (p.extension(path).toLowerCase() != '.pdf') {
    path = '$path.pdf';
    // The dialog asked about overwriting `chosen`, not this name.
    if (File(path).existsSync()) {
      throw StateError('Ya existe "${p.basename(path)}". Elige otro nombre.');
    }
  }
  if (sourcePath != null &&
      (p.equals(path, sourcePath) || await _sameContent(path, sourcePath))) {
    throw OverwriteOriginalError(
      'No se puede sobrescribir el PDF original. Elige otro nombre.',
    );
  }
  return path;
}

/// A saved project works on an internal copy, so the user's original can only
/// be recognised by its content.
Future<bool> _sameContent(String a, String b) async {
  final fileA = File(a);
  final fileB = File(b);
  if (!fileA.existsSync() || !fileB.existsSync()) return false;
  if (await fileA.length() != await fileB.length()) return false;
  return listEquals(await fileA.readAsBytes(), await fileB.readAsBytes());
}

final exportProvider =
    AsyncNotifierProvider<ExportNotifier, void>(ExportNotifier.new);
