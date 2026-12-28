import 'dart:ui' as ui;

import 'package:bp_pdf/services/image_loader/remove_background.dart';
import 'package:flutter_test/flutter_test.dart';

/// Applies it to a 100x20 picture and returns the pixel at ([x], 10), as RGBA.
Future<List<int> Function(int x)> _process(
    void Function(ui.Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final image = await recorder.endRecording().toImage(100, 20);
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  final out = await removeBackground(png.buffer.asUint8List());
  final codec = await ui.instantiateImageCodec(out);
  final result = (await codec.getNextFrame()).image;
  expect((result.width, result.height), (100, 20));
  final rgba =
      (await result.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
  return (int x) => [
        for (var c = 0; c < 4; c++) rgba.getUint8((10 * 100 + x) * 4 + c)
      ];
}

void _fill(ui.Canvas canvas, double left, double width, int argb) =>
    canvas.drawRect(ui.Rect.fromLTWH(left, 0, width, 20),
        ui.Paint()..color = ui.Color(argb));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('white paper disappears and the ink keeps its colour', () async {
    final at = await _process((c) {
      _fill(c, 0, 100, 0xFFFFFFFF);
      _fill(c, 40, 10, 0xFF14288C);
    });
    expect(at(10)[3], 0);
    expect(at(80)[3], 0);
    expect(at(45), [0x14, 0x28, 0x8C, 255]);
  });

  test('so does the greyish, unevenly lit paper of a photo', () async {
    final at = await _process((c) {
      _fill(c, 0, 50, 0xFFD2CDBE);
      _fill(c, 50, 50, 0xFFBEB9AC); // Ten per cent darker.
      _fill(c, 20, 10, 0xFF202020);
    });
    expect(at(10)[3], 0);
    expect(at(75)[3], 0);
    expect(at(25)[3], 255);
  });

  test('a picture that was already transparent keeps its ink', () async {
    final at = await _process((c) => _fill(c, 40, 10, 0xFF000000));
    expect(at(10)[3], 0);
    expect(at(45), [0, 0, 0, 255]);
  });

  test('a picture on a dark background is left alone', () async {
    final at = await _process((c) => _fill(c, 0, 100, 0xFF101010));
    expect(at(50), [0x10, 0x10, 0x10, 255]);
  });
}
