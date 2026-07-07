import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bp_pdf/app/theme/app_theme.dart';

void main() {
  group('AppTheme', () {
    test('light theme uses Material 3 with light brightness', () {
      final theme = AppTheme.light();

      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.brightness, Brightness.light);
    });

    test('dark theme uses Material 3 with dark brightness', () {
      final theme = AppTheme.dark();

      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.brightness, Brightness.dark);
    });

    test('app bar blends with the surface in both themes', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        expect(theme.appBarTheme.backgroundColor, theme.colorScheme.surface);
        expect(theme.appBarTheme.foregroundColor, theme.colorScheme.onSurface);
        expect(theme.appBarTheme.elevation, 0);
      }
    });
  });
}
