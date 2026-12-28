import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A picture ready to be placed on a page.
class LoadedImage {
  const LoadedImage({
    required this.pngBase64,
    required this.width,
    required this.height,
  });

  final String pngBase64;
  final int width;
  final int height;
}

/// Longest side kept, in pixels: enough to print a full page at 150 dpi without
/// storing a whole camera photo in every document.
const int kMaxImageSide = 1600;

/// Decodes a PNG or JPG and turns it into a PNG of at most [kMaxImageSide],
/// with the camera's rotation already applied: the PDF would ignore it.
///
/// Throws if [bytes] are not a picture.
Future<LoadedImage> loadImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (width, height) {
      if (max(width, height) <= kMaxImageSide) return const ui.TargetImageSize();
      // Only one side: the other one follows the proportions.
      return width >= height
          ? const ui.TargetImageSize(width: kMaxImageSide)
          : const ui.TargetImageSize(height: kMaxImageSide);
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('No se pudo procesar la imagen.');
      return LoadedImage(
        pngBase64: base64Encode(png.buffer.asUint8List()),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
