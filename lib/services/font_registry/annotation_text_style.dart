import 'package:flutter/painting.dart';

/// Inner padding of a text annotation, in PDF points.
///
/// Shared by the on-screen overlay and the exporter: both must lay text out
/// identically or the exported PDF will not match what the user saw (R5).
const double kTextPaddingX = 3;
const double kTextPaddingY = 2;

/// Style of a text annotation. `inherit: false` keeps the app theme (letter
/// spacing, line height) from leaking into the annotation.
TextStyle annotationTextStyle({
  required String fontFamily,
  required double fontSize,
  required int colorArgb,
}) =>
    TextStyle(
      inherit: false,
      fontFamily: fontFamily,
      fontSize: fontSize,
      color: Color(colorArgb),
      height: 1.2,
      textBaseline: TextBaseline.alphabetic,
    );
