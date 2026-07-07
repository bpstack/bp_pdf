import 'package:flutter_test/flutter_test.dart';

import 'package:bp_pdf/services/font_registry/font_registry.dart';

void main() {
  group('FontRegistry', () {
    test('curated set contains the five bundled families', () {
      final names = FontRegistry.curado.map((f) => f.family).toList();

      expect(names, <String>[
        'Roboto',
        'Open Sans',
        'Lato',
        'Merriweather',
        'Source Code Pro',
      ]);
    });

    test('byName returns the matching family', () {
      final f = FontRegistry.byName('Merriweather');

      expect(f, isNotNull);
      expect(f!.assetPath, 'assets/fonts/Merriweather-Regular.ttf');
    });

    test('byName returns null for unknown or wrongly-cased names', () {
      expect(FontRegistry.byName('Comic Sans'), isNull);
      expect(FontRegistry.byName('roboto'), isNull);
      expect(FontRegistry.byName(''), isNull);
    });

    test('every family uses a permissive license (ROADMAP rule)', () {
      const allowed = <String>{'OFL-1.1', 'Apache-2.0', 'MIT', 'BSD-3-Clause'};

      for (final f in FontRegistry.curado) {
        expect(allowed, contains(f.license), reason: f.family);
      }
    });

    test('asset paths point to bundled TTF files', () {
      for (final f in FontRegistry.curado) {
        expect(f.assetPath, startsWith('assets/fonts/'), reason: f.family);
        expect(f.assetPath, endsWith('.ttf'), reason: f.family);
      }
    });
  });
}
