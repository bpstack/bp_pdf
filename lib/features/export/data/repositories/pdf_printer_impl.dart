import 'dart:math' show min;

import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';

import '../../../../services/pdf_opener/open_pdf_bytes.dart';
import '../../domain/repositories/pdf_printer.dart';

/// Android and Linux: the `printing` plugin.
class PluginPdfPrinter implements PdfPrinter {
  const PluginPdfPrinter();

  @override
  Future<bool> print({required Uint8List bytes, required String name}) =>
      Printing.layoutPdf(
        name: name,
        dynamicLayout: false,
        onLayout: (_) => bytes,
      );
}

/// Windows: pages are rendered here and handed to `print_channel.cpp`.
/// See that file for why the plugin cannot be used.
class WindowsPdfPrinter implements PdfPrinter {
  const WindowsPdfPrinter();

  static const _channel = MethodChannel('bp_pdf/print');

  /// The exported pages are 200 dpi images; more would only cost memory.
  static const double _maxDpi = 300;

  @override
  Future<bool> print({required Uint8List bytes, required String name}) async {
    final doc = await openPdfBytes(bytes, sourceName: 'print:$name');
    try {
      final job = await _channel.invokeMapMethod<String, int>('begin', {
        'name': name,
        'pageCount': doc.pages.length,
      });
      if (job == null) return false;
      try {
        final last = min(job['to']!, doc.pages.length);
        for (var n = job['from']!; n <= last; n++) {
          await _printPage(doc.pages[n - 1], job);
        }
        await _channel.invokeMethod<void>('end');
        return true;
      } catch (_) {
        await _channel.invokeMethod<void>('abort');
        rethrow;
      }
    } finally {
      await doc.dispose();
    }
  }

  Future<void> _printPage(PdfPage page, Map<String, int> job) async {
    final fit = fitToPaper(
      pageWidth: page.width,
      pageHeight: page.height,
      paperWidth: job['width']!,
      paperHeight: job['height']!,
      dpiX: job['dpiX']!,
      dpiY: job['dpiY']!,
    );
    // Upright pixel size: the rotation, if any, is applied by the renderer.
    final dpi = min(_maxDpi, min(job['dpiX']!, job['dpiY']!).toDouble());
    final w = (page.width * fit.scale * dpi / 72).round();
    final h = (page.height * fit.scale * dpi / 72).round();
    final image = await page.render(
      fullWidth: (fit.rotated ? h : w).toDouble(),
      fullHeight: (fit.rotated ? w : h).toDouble(),
      rotationOverride: fit.rotated ? page.rotation.rotateCW90 : null,
    );
    if (image == null) {
      throw StateError('No se pudo imprimir la página ${page.pageNumber}.');
    }
    try {
      await _channel.invokeMethod<void>('page', {
        'pixels': image.pixels,
        'pixelWidth': image.width,
        'pixelHeight': image.height,
        'x': fit.x,
        'y': fit.y,
        'width': fit.width,
        'height': fit.height,
      });
    } finally {
      image.dispose();
    }
  }
}

typedef PaperFit = ({
  int x,
  int y,
  int width,
  int height,
  double scale,
  bool rotated,
});

/// Centres a page (points) on the printable area (device pixels). Shrinks it if
/// it does not fit, never enlarges it, and turns it when the orientations differ.
PaperFit fitToPaper({
  required double pageWidth,
  required double pageHeight,
  required int paperWidth,
  required int paperHeight,
  required int dpiX,
  required int dpiY,
}) {
  final areaW = paperWidth * 72 / dpiX;
  final areaH = paperHeight * 72 / dpiY;
  final rotated = (pageWidth > pageHeight) != (areaW > areaH) &&
      pageWidth != pageHeight;
  final w = rotated ? pageHeight : pageWidth;
  final h = rotated ? pageWidth : pageHeight;
  final scale = min(1.0, min(areaW / w, areaH / h));
  final width = (w * scale * dpiX / 72).round();
  final height = (h * scale * dpiY / 72).round();
  return (
    x: (paperWidth - width) ~/ 2,
    y: (paperHeight - height) ~/ 2,
    width: width,
    height: height,
    scale: scale,
    rotated: rotated,
  );
}
