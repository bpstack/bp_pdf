import 'dart:async';
import 'dart:isolate';
import 'dart:math' show min;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Makes the paper of a scanned or photographed signature transparent, leaving
/// the ink. Takes and returns a PNG.
Future<Uint8List> removeBackground(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final ui.Image source;
  try {
    source = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final width = source.width;
  final height = source.height;
  final ByteData? data;
  try {
    data = await source.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  } finally {
    source.dispose();
  }
  if (data == null) throw StateError('No se pudo procesar la imagen.');

  final pixels = await _inkOnlyInBackground(data.buffer.asUint8List());
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
      pixels, width, height, ui.PixelFormat.rgba8888, done.complete);
  final result = await done.future;
  try {
    final out = await result.toByteData(format: ui.ImageByteFormat.png);
    if (out == null) throw StateError('No se pudo procesar la imagen.');
    return out.buffer.asUint8List();
  } finally {
    result.dispose();
  }
}

// Apart, so that the isolate only captures the pixels.
Future<Uint8List> _inkOnlyInBackground(Uint8List rgba) =>
    Isolate.run(() => _inkOnly(rgba));

/// [rgba] with straight alpha in, premultiplied out.
Uint8List _inkOnly(Uint8List rgba) {
  final count = rgba.length ~/ 4;

  // What was already transparent counts as white paper.
  final histogram = List.generate(3, (_) => Uint32List(256));
  for (var i = 0; i < rgba.length; i += 4) {
    final a = rgba[i + 3];
    for (var c = 0; c < 3; c++) {
      final v = (rgba[i + c] * a + 255 * (255 - a)) ~/ 255;
      rgba[i + c] = v;
      histogram[c][v]++;
    }
  }

  // The paper is most of the picture and lighter than the ink. Measured rather
  // than taken as white: in a photo it is grey or yellowish. A dark picture has
  // no paper to remove, hence the floor.
  final paper = [
    for (final h in histogram) _percentile(h, count * 3 ~/ 4).clamp(128, 255),
  ];

  for (var i = 0; i < rgba.length; i += 4) {
    // 1 is as light as the paper; coloured ink is dark in at least one channel.
    var ratio = 1.0;
    for (var c = 0; c < 3; c++) {
      ratio = min(ratio, rgba[i + c] / paper[c]);
    }
    // Above 0.85, paper with its shadows; below 0.55, ink; soft edge between.
    final alpha = ((0.85 - ratio) / 0.30).clamp(0.0, 1.0);
    for (var c = 0; c < 3; c++) {
      // Take the paper's share out of the edges, or they would show a halo.
      // Already multiplied by alpha, as the engine expects.
      rgba[i + c] = (rgba[i + c] - (1 - alpha) * paper[c])
          .clamp(0.0, 255 * alpha)
          .floor();
    }
    rgba[i + 3] = (255 * alpha).floor();
  }
  return rgba;
}

int _percentile(Uint32List histogram, int position) {
  var seen = 0;
  for (var v = 0; v < 256; v++) {
    seen += histogram[v];
    if (seen > position) return v;
  }
  return 255;
}
