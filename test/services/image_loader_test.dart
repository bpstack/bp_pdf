import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bp_pdf/services/image_loader/image_loader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/make_png.dart';

Future<(ui.Image, ByteData)> _decode(String base64) async {
  final codec = await ui.instantiateImageCodec(base64Decode(base64));
  final image = (await codec.getNextFrame()).image;
  return (image, (await image.toByteData())!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a small picture keeps its size and its transparency', () async {
    final loaded = await loadImage(await makePng(40, 20));
    expect((loaded.width, loaded.height), (40, 20));
    final (image, rgba) = await _decode(loaded.pngBase64);
    expect((image.width, image.height), (40, 20));
    expect(rgba.getUint8(3), 255, reason: 'left half is opaque');
    expect(rgba.getUint8(39 * 4 + 3), 0, reason: 'right half is transparent');
  });

  test('a large picture is reduced and keeps its proportions', () async {
    final wide = await loadImage(await makePng(3200, 800));
    expect((wide.width, wide.height), (1600, 400));
    final tall = await loadImage(await makePng(800, 3200));
    expect((tall.width, tall.height), (400, 1600));
  });

  test('a photo is turned the way the camera says', () async {
    // Stored lying down, 60x30, red on the left. Turned 90 degrees clockwise it
    // stands up with red on top.
    final loaded =
        await loadImage(File('test/fixtures/rotated.jpg').readAsBytesSync());
    expect((loaded.width, loaded.height), (30, 60));
    final (_, rgba) = await _decode(loaded.pngBase64);
    const top = (5 * 30 + 15) * 4;
    const bottom = (55 * 30 + 15) * 4;
    expect(rgba.getUint8(top), greaterThan(200));
    expect(rgba.getUint8(bottom), lessThan(50));
  });

  test('a file that is not a picture is rejected', () async {
    await expectLater(
        loadImage(Uint8List.fromList(utf8.encode('hola'))), throwsA(anything));
  });
}
