import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import '../features/pdf_viewer/presentation/screens/viewer_screen.dart';

class BpPdfApp extends StatelessWidget {
  const BpPdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BP PDF',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const ViewerScreen(),
    );
  }
}
