import 'dart:typed_data';
import 'dart:ui' as ui;

/// A PNG whose left half is opaque red and whose right half is transparent.
Future<Uint8List> makePng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
    ui.Paint()
      ..color = const ui.Color(0xFFFF0000)
      ..isAntiAlias = false,
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
