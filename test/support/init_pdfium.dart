import 'dart:io';

import 'package:pdfrx/pdfrx.dart';

/// [pdfrxInitialize] for tests. On Linux pdfium is looked up next to the test
/// runner, where it is not, and the failure hangs instead of being reported.
Future<void> initPdfium() async {
  final built = File('build/native_assets/linux/libpdfium.so').absolute;
  if (Platform.isLinux && built.existsSync()) {
    Pdfrx.pdfiumModulePath = built.path;
  }
  await pdfrxInitialize();
}
