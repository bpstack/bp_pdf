import 'dart:convert';
import 'dart:ui' as ui;

import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/domain/entities/page_rect.dart';
import 'package:bp_pdf/features/annotation/domain/entities/pdf_point.dart';
import 'package:bp_pdf/features/export/data/repositories/raster_pdf_exporter.dart';
import 'package:bp_pdf/services/font_registry/font_registry.dart';
import 'package:bp_pdf/services/pdf_opener/open_pdf_bytes.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/init_pdfium.dart';
import '../../support/make_png.dart';

/// First page rendered at 1 px per point.
class _Page {
  _Page(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final ByteData rgba;

  (int, int, int) at(int x, int y) {
    final i = (y * width + x) * 4;
    return (rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2));
  }

  /// Number of pixels darker than mid-grey inside the area.
  int dark(int left, int top, int w, int h) {
    var n = 0;
    for (var y = top; y < top + h; y++) {
      for (var x = left; x < left + w; x++) {
        final (r, g, b) = at(x, y);
        if (r + g + b < 384) n++;
      }
    }
    return n;
  }
}

Future<_Page> _render(PdfDocument doc) async {
  final page = doc.pages.first;
  final raw = await page.render(fullWidth: page.width, fullHeight: page.height);
  final image = await raw!.createImage();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return _Page(image.width, image.height, data!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PdfDocument source;

  setUpAll(() async {
    for (final f in FontRegistry.curado) {
      await (FontLoader(f.family)..addFont(rootBundle.load(f.assetPath))).load();
    }
    await initPdfium();
    source = await PdfDocument.openFile('test/fixtures/multipage.pdf');
  });
  tearDownAll(() => source.dispose());

  Future<_Page> export(List<Annotation> annotations) async {
    final bytes = await RasterPdfExporter(
      document: source,
      annotations: annotations,
    ).buildBytes(dpi: 72);
    final out = await openPdfBytes(bytes, sourceName: 'exported');
    expect(out.pages.length, source.pages.length);
    final page = await _render(out);
    await out.dispose();
    return page;
  }

  const white = Annotation.rect(
    id: 'white',
    pageNumber: 1,
    rect: PageRect(x: 0, y: 0, width: 612, height: 792),
    colorArgb: 0xFFFFFFFF,
  );

  test('a highlight is translucent and keeps the text below readable', () async {
    const area = PageRect(x: 150, y: 70, width: 300, height: 50);
    final plain = await _render(source);
    final page = await export(const [
      Annotation.highlight(id: 'h', pageNumber: 1, rect: area),
    ]);
    // Title of the fixture lies inside the area.
    final before = plain.dark(150, 70, 300, 50);
    expect(before, greaterThan(100));
    expect(page.dark(150, 70, 300, 50), greaterThan(before ~/ 2));
    // Empty paper turns pale yellow (40 %), not solid yellow.
    final (r, g, b) = page.at(153, 118);
    expect((r, g), (255, 255));
    expect(b, inInclusiveRange(140, 165));
  });

  test('a picture is drawn in place and what is transparent shows the page',
      () async {
    final page = await export([
      white,
      const Annotation.rect(
        id: 'blue',
        pageNumber: 1,
        rect: PageRect(x: 100, y: 200, width: 80, height: 40),
        colorArgb: 0xFF0000FF,
      ),
      Annotation.image(
        id: 'i',
        pageNumber: 1,
        rect: const PageRect(x: 100, y: 200, width: 80, height: 40),
        pngBase64: base64Encode(await makePng(80, 40)),
      ),
    ]);
    final (r1, _, b1) = page.at(120, 220);
    expect(r1, greaterThan(240), reason: 'left half: the red picture');
    expect(b1, lessThan(15));
    final (r2, _, b2) = page.at(160, 220);
    expect(r2, lessThan(15), reason: 'right half: the blue box behind');
    expect(b2, greaterThan(240));
    expect(page.at(120, 195), (255, 255, 255), reason: 'above');
    expect(page.at(120, 245), (255, 255, 255), reason: 'below');
  });

  test('a picture can be faded and lose its white background', () async {
    // Left half red, right half white.
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
      ..drawRect(const ui.Rect.fromLTWH(0, 0, 10, 40),
          ui.Paint()..color = const ui.Color(0xFFFF0000));
    final image = await recorder.endRecording().toImage(80, 40);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final data = base64Encode(png!.buffer.asUint8List());

    const box = PageRect(x: 100, y: 200, width: 80, height: 40);
    const blue = Annotation.rect(
        id: 'b', pageNumber: 1, rect: box, colorArgb: 0xFF0000FF);

    final faded = await export([
      white,
      Annotation.image(
          id: 'i', pageNumber: 1, rect: box, pngBase64: data, opacity: 0.5),
    ]);
    final (r, g, _) = faded.at(105, 220);
    expect(r, greaterThan(240));
    expect(g, inInclusiveRange(115, 140), reason: 'half red over white');

    final clean = await export([
      white,
      blue,
      Annotation.image(
          id: 'i',
          pageNumber: 1,
          rect: box,
          pngBase64: data,
          removeBackground: true),
    ]);
    final (r1, _, b1) = clean.at(105, 220);
    expect((r1 > 240, b1 < 15), (true, true), reason: 'the ink stays');
    final (r2, _, b2) = clean.at(160, 220);
    expect((r2 < 15, b2 > 240), (true, true), reason: 'the box shows through');
  });

  test('annotations are drawn in list order', () async {
    const r = PageRect(x: 100, y: 100, width: 50, height: 50);
    final page = await export(const [
      Annotation.rect(id: 'r', pageNumber: 1, rect: r, colorArgb: 0xFFFFFFFF),
      Annotation.highlight(
          id: 'h', pageNumber: 1, rect: r, colorArgb: 0xFFFF0000, opacity: 1),
    ]);
    final (red, green, _) = page.at(125, 125);
    expect(red, greaterThan(240));
    expect(green, lessThan(15));
  });

  test('text wraps inside its box and is clipped to it', () async {
    final page = await export(const [
      white,
      Annotation.text(
        id: 't',
        pageNumber: 1,
        rect: PageRect(x: 40, y: 100, width: 100, height: 40),
        text: 'Texto largo que debe partirse en varias líneas seguidas',
        fontFamily: 'Roboto',
        fontSize: 14,
        colorArgb: 0xFF000000,
      ),
    ]);
    expect(page.dark(40, 100, 100, 18), greaterThan(20), reason: 'line 1');
    expect(page.dark(40, 120, 100, 16), greaterThan(20), reason: 'line 2');
    expect(page.dark(142, 90, 300, 100), 0, reason: 'right of the box');
    expect(page.dark(40, 142, 100, 100), 0, reason: 'below the box');
  });

  test('explicit line breaks are kept', () async {
    final page = await export(const [
      white,
      Annotation.text(
        id: 't',
        pageNumber: 1,
        rect: PageRect(x: 40, y: 100, width: 0, height: 0),
        text: 'HHHH\n\nHHHH',
        fontFamily: 'Roboto',
        fontSize: 20,
        colorArgb: 0xFF000000,
      ),
    ]);
    // Line height is 1.2 × 20 = 24, plus 2 of padding.
    expect(page.dark(40, 102, 100, 24), greaterThan(20));
    expect(page.dark(40, 127, 100, 22), 0);
    expect(page.dark(40, 150, 100, 24), greaterThan(20));
  });

  test('characters missing from the font do not break the export', () async {
    final page = await export(const [
      white,
      Annotation.text(
        id: 't',
        pageNumber: 1,
        rect: PageRect(x: 40, y: 100, width: 0, height: 0),
        text: 'HHHH ✓',
        fontFamily: 'Lato',
        fontSize: 20,
        colorArgb: 0xFF000000,
      ),
    ]);
    expect(page.dark(40, 100, 60, 30), greaterThan(20));
  });

  test('the colours of the original page are kept', () async {
    Future<PdfDocument> exported(
        PdfDocument document, List<Annotation> annotations) async {
      final bytes =
          await RasterPdfExporter(document: document, annotations: annotations)
              .buildBytes(dpi: 72);
      return openPdfBytes(bytes, sourceName: 'colours');
    }

    // A page with a pure red square, exported again as the original.
    final red = await exported(source, const [
      Annotation.rect(
        id: 'r',
        pageNumber: 1,
        rect: PageRect(x: 100, y: 100, width: 50, height: 50),
        colorArgb: 0xFFFF0000,
      ),
    ]);
    final again = await exported(red, const []);
    expect((await _render(again)).at(125, 125), (255, 0, 0));
    await again.dispose();
    await red.dispose();
  });

  test('a text by the right edge wraps instead of being cut', () async {
    final page = await export(const [
      white,
      Annotation.text(
        id: 't',
        pageNumber: 1,
        rect: PageRect(x: 500, y: 100, width: 0, height: 0),
        text: 'Texto que no cabe hasta el borde',
        fontFamily: 'Roboto',
        fontSize: 14,
        colorArgb: 0xFF000000,
      ),
    ]);
    expect(page.dark(500, 120, 112, 16), greaterThan(20), reason: 'line 2');
  });

  test('a dot is visible in the saved PDF', () async {
    final page = await export(const [
      white,
      Annotation.stroke(
        id: 's',
        pageNumber: 1,
        points: [PagePoint(x: 100, y: 100), PagePoint(x: 100.01, y: 100)],
        rect: PageRect(x: 95, y: 95, width: 10, height: 10),
        colorArgb: 0xFF000000,
        strokeWidth: 10,
      ),
    ]);
    expect(page.dark(94, 94, 12, 12), greaterThan(50));
  });
}
