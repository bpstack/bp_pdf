import 'dart:convert' show base64Decode;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextPainter, TextSpan;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' as pdflib;
// Not exported by `pdf.dart`; needed by [_PageImage].
// ignore: implementation_imports
import 'package:pdf/src/priv.dart' show PdfNum;
import 'package:pdf/widgets.dart' as pw;
// Hide PdfPoint to avoid collision with pdf package's PdfPoint (pdflib.PdfPoint).
// PdfDocument from this import is pdfrx's; pdflib.PdfDocument is the output PDF.
import 'package:pdfrx/pdfrx.dart' hide PdfPoint;

import '../../../../features/annotation/domain/entities/annotation.dart';
import '../../../../services/font_registry/annotation_text_style.dart';
import '../../../../services/font_registry/font_registry.dart';
import '../../../../services/image_loader/remove_background.dart';
import '../../domain/repositories/pdf_exporter.dart';

/// Opción A export:
///  1. Rasterise each page at [dpi] using pdfrx.
///  2. Build a new PDF with the `pdf` package, placing the raster as background.
///  3. Draw all annotations on top in PDF-point coordinates, in list order
///     (the z-order the user sees on screen).
///  4. Write the result to [outputPath] — original file is never touched.
///
/// Fonts from the curated set are embedded using their TTF
/// assets so they display correctly in other PDF readers.
class RasterPdfExporter implements PdfExporter {
  const RasterPdfExporter({
    required this.document,
    required this.annotations,
  });

  final PdfDocument document;
  final List<Annotation> annotations;

  @override
  Future<void> export({
    required int dpi,
    required String outputPath,
    ExportProgress? onProgress,
  }) async {
    final bytes = await buildBytes(dpi: dpi, onProgress: onProgress);
    // Write aside and rename: a failed save must not destroy the previous one.
    final tmp = File('$outputPath.tmp');
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(outputPath);
    } on FileSystemException {
      if (tmp.existsSync()) await tmp.delete();
      rethrow;
    }
  }

  @override
  Future<Uint8List> buildBytes({
    required int dpi,
    ExportProgress? onProgress,
  }) async {
    // Preload and embed all curated fonts
    final Map<String, pw.Font> fonts = {};
    for (final family in FontRegistry.curado) {
      final data = await rootBundle.load(family.assetPath);
      fonts[family.family] = pw.Font.ttf(data);
    }

    final pdfDoc = pw.Document(compress: true);
    final rasterScale = dpi / 72.0;

    for (int i = 0; i < document.pages.length; i++) {
      final page = document.pages[i];
      final pageNum = i + 1;
      final pageW = page.width;
      final pageH = page.height;

      // Rasterise original page at target DPI. A page that cannot be rendered
      // aborts the export: skipping it would silently lose content.
      final pdfImage = await page.render(
        fullWidth: pageW * rasterScale,
        fullHeight: pageH * rasterScale,
      );
      if (pdfImage == null) {
        throw StateError('No se pudo procesar la página $pageNum.');
      }

      final _PageImage background;
      try {
        background =
            await _compress(pdfImage.pixels, pdfImage.width, pdfImage.height);
      } finally {
        pdfImage.dispose();
      }

      final pageAnnotations =
          annotations.where((a) => a.pageNumber == pageNum).toList();
      final texts = <String, _TextLayout>{
        for (final a in pageAnnotations.whereType<TextAnnotation>())
          a.id: await _layoutText(a, rasterScale, pageW),
      };
      final pictures = <String, Uint8List>{
        for (final a in pageAnnotations.whereType<ImageAnnotation>())
          a.id: a.removeBackground
              ? await removeBackground(base64Decode(a.pngBase64))
              : base64Decode(a.pngBase64),
      };

      pdfDoc.addPage(
        pw.Page(
          pageFormat: pdflib.PdfPageFormat(pageW, pageH),
          margin: pw.EdgeInsets.zero,
          build: (context) => pw.CustomPaint(
            size: pdflib.PdfPoint(pageW, pageH),
            painter: (canvas, _) {
              canvas.drawImage(
                  background.toPdf(context.document), 0, 0, pageW, pageH);
              for (final a in pageAnnotations) {
                canvas.saveContext();
                _drawAnnotation(
                    canvas, context, a, pageH, fonts, texts, pictures);
                canvas.restoreContext();
              }
            },
          ),
        ),
      );
      onProgress?.call(pageNum, document.pages.length);
    }

    return pdfDoc.save(enableEventLoopBalancing: true);
  }

  /// Turns BGRA pixels into a compressed RGB stream, off the UI thread: left to
  /// the `pdf` package, it freezes the window and keeps every page uncompressed
  /// in memory until the end. The page is opaque, so alpha is dropped.
  static Future<_PageImage> _compress(Uint8List bgra, int width, int height) async {
    final data = await Isolate.run(() {
      final rgb = Uint8List(width * height * 3);
      for (var i = 0, o = 0; o < rgb.length; i += 4, o += 3) {
        rgb[o] = bgra[i + 2];
        rgb[o + 1] = bgra[i + 1];
        rgb[o + 2] = bgra[i];
      }
      return Uint8List.fromList(zlib.encode(rgb));
    });
    return _PageImage(width, height, data);
  }

  // ---------------------------------------------------------------------------
  // Drawing. PdfGraphics origin = bottom-left → flip Y: pdf_y = pageH - y.
  // ---------------------------------------------------------------------------

  void _drawAnnotation(
    pdflib.PdfGraphics canvas,
    pw.Context context,
    Annotation a,
    double pageH,
    Map<String, pw.Font> fonts,
    Map<String, _TextLayout> texts,
    Map<String, Uint8List> pictures,
  ) {
    switch (a) {
      case RectAnnotation(:final colorArgb, :final opacity) ||
            HighlightAnnotation(:final colorArgb, :final opacity):
        canvas
          // PdfColor's alpha is ignored by the `pdf` package; transparency
          // must go through the graphic state.
          ..setGraphicState(pdflib.PdfGraphicState(opacity: opacity))
          ..setFillColor(_pdfColor(colorArgb))
          ..drawRect(a.rect.x, pageH - a.rect.y - a.rect.height, a.rect.width,
              a.rect.height)
          ..fillPath();

      case StrokeAnnotation(:final points, :final strokeWidth, :final colorArgb):
        if (points.length < 2) return;
        canvas
          ..setStrokeColor(_pdfColor(colorArgb))
          ..setLineWidth(strokeWidth)
          ..setLineCap(pdflib.PdfLineCap.round)
          ..setLineJoin(pdflib.PdfLineJoin.round)
          ..moveTo(points.first.x, pageH - points.first.y);
        for (final p in points.skip(1)) {
          canvas.lineTo(p.x, pageH - p.y);
        }
        canvas.strokePath();

      case ImageAnnotation(:final opacity):
        canvas
          ..setGraphicState(pdflib.PdfGraphicState(opacity: opacity))
          ..drawImage(
            pdflib.PdfImage.file(context.document, bytes: pictures[a.id]!),
            a.rect.x,
            pageH - a.rect.y - a.rect.height,
            a.rect.width,
            a.rect.height,
          );

      case TextAnnotation():
        final layout = texts[a.id]!;
        if (a.rect.width > 0 && a.rect.height > 0) {
          // Fixed box: text is clipped to it, as on screen.
          canvas
            ..drawRect(a.rect.x, pageH - a.rect.y - a.rect.height,
                a.rect.width, a.rect.height)
            ..clipPath();
        }
        final left = a.rect.x + kTextPaddingX;
        final top = a.rect.y + kTextPaddingY;
        final png = layout.png;
        if (png != null) {
          final image = pdflib.PdfImage.file(context.document, bytes: png);
          canvas.drawImage(image, left, pageH - top - layout.height,
              layout.width, layout.height);
          return;
        }
        final font =
            (fonts[a.fontFamily] ?? fonts.values.first).getFont(context);
        canvas.setFillColor(_pdfColor(a.colorArgb));
        for (final line in layout.lines) {
          if (line.text.isEmpty) continue;
          canvas.drawString(
              font, a.fontSize, line.text, left, pageH - top - line.baseline);
        }
    }
  }

  /// Lays the text out with Flutter's own engine so that line breaks and
  /// baselines match the overlay.
  Future<_TextLayout> _layoutText(
      TextAnnotation a, double rasterScale, double pageWidth) async {
    final painter = TextPainter(
      text: TextSpan(
        text: a.text,
        style: annotationTextStyle(
          fontFamily: a.fontFamily,
          fontSize: a.fontSize,
          colorArgb: a.colorArgb,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    );
    try {
      painter.layout(
        maxWidth: (textMaxWidth(
                  boxWidth: a.rect.width,
                  x: a.rect.x,
                  pageWidth: pageWidth,
                ) -
                2 * kTextPaddingX)
            .clamp(0.0, double.infinity),
      );

      final family =
          FontRegistry.byName(a.fontFamily) ?? FontRegistry.curado.first;
      final glyphs = pdflib.TtfParser(await rootBundle.load(family.assetPath))
          .charToGlyphIndexMap;
      final embeddable = a.text.runes
          .every((r) => r == 0x0A || r == 0x0D || (glyphs[r] ?? 0) != 0);

      return _TextLayout(
        width: painter.width,
        height: painter.height,
        lines: _lines(painter, a.text),
        // Characters missing from the font (✓, emoji…) are drawn on screen with
        // a system font we cannot embed: rasterise that annotation instead.
        png: embeddable ? null : await _rasterise(painter, rasterScale),
      );
    } finally {
      painter.dispose();
    }
  }

  static List<_TextLine> _lines(TextPainter painter, String text) {
    final lines = <_TextLine>[];
    var offset = 0;
    for (final metrics in painter.computeLineMetrics()) {
      final range = painter.getLineBoundary(ui.TextPosition(offset: offset));
      final end = range.end < offset ? offset : range.end;
      lines.add(_TextLine(
        text.substring(offset, end).trimRight(),
        metrics.baseline,
      ));
      offset = end;
      if (offset < text.length && text[offset] == '\n') offset++;
    }
    return lines;
  }

  static Future<Uint8List> _rasterise(TextPainter painter, double scale) async {
    final recorder = ui.PictureRecorder();
    painter.paint(ui.Canvas(recorder)..scale(scale), ui.Offset.zero);
    final picture = recorder.endRecording();
    try {
      return _toPng(await picture.toImage(
        (painter.width * scale).ceil().clamp(1, 8192),
        (painter.height * scale).ceil().clamp(1, 8192),
      ));
    } finally {
      picture.dispose();
    }
  }

  /// Encodes and disposes [image].
  static Future<Uint8List> _toPng(ui.Image image) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('No se pudo codificar una imagen.');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  static pdflib.PdfColor _pdfColor(int argb) =>
      pdflib.PdfColor.fromInt(argb | 0xFF000000);
}

/// A page's picture, already compressed as a PDF stream.
class _PageImage {
  const _PageImage(this.width, this.height, this.data);
  final int width;
  final int height;
  final Uint8List data;

  pdflib.PdfImage toPdf(pdflib.PdfDocument document) {
    // `PdfImage` only takes raw pixels, so start from an empty one. Data that
    // declares its filter is written as is.
    final image = pdflib.PdfImage(document,
        image: Uint8List(0), width: 0, height: 0, alpha: false);
    image.params['/Width'] = PdfNum(width);
    image.params['/Height'] = PdfNum(height);
    image.params['/Filter'] = const pdflib.PdfName('/FlateDecode');
    image.buf.putBytes(data);
    return image;
  }
}

class _TextLayout {
  const _TextLayout({
    required this.width,
    required this.height,
    required this.lines,
    this.png,
  });

  final double width;
  final double height;
  final List<_TextLine> lines;
  final Uint8List? png;
}

class _TextLine {
  const _TextLine(this.text, this.baseline);
  final String text;
  final double baseline;
}
