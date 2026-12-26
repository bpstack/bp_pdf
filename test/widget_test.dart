import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bp_pdf/app/app.dart';

void main() {
  testWidgets('App boots and shows the empty state', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: BpPdfApp()));
    await tester.pump();

    expect(find.text('BP PDF'), findsOneWidget);
    expect(find.text('Abre un PDF para empezar'), findsOneWidget);
  });
}
