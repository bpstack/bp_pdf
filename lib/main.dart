import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'features/pdf_viewer/presentation/providers/pdf_session_provider.dart';

/// On desktop, "Open with" passes the path of the file in [args].
void main(List<String> args) {
  final path = args.where((a) => !a.startsWith('-')).firstOrNull;
  runApp(ProviderScope(
    overrides: [launchFileProvider.overrideWithValue(path)],
    child: const BpPdfApp(),
  ));
}
