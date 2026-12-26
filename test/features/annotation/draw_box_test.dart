import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/presentation/providers/annotation_providers.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/annotation_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

class _Page extends Fake implements PdfPage {
  @override
  int get pageNumber => 1;
  @override
  double get width => 200;
  @override
  double get height => 200;
}

void main() {
  // A 200 pt page shown at 400 px: one point is two pixels.
  Future<ProviderContainer> pumpLayer(
      WidgetTester tester, AnnotationTool tool) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(annotationToolProvider.notifier).set(tool);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.square(
              dimension: 400, child: AnnotationLayer(page: _Page())),
        ),
      ),
    ));
    return c;
  }

  testWidgets('dragging highlights exactly the dragged area', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addHighlight);
    // From bottom-right to top-left: the direction must not matter.
    await tester.dragFrom(const Offset(300, 200), const Offset(-200, -100));
    await tester.pump();

    final a = c.read(annotationsProvider).single;
    expect(a, isA<HighlightAnnotation>());
    expect([a.rect.x, a.rect.y, a.rect.width, a.rect.height], [50, 50, 100, 50]);
    expect(c.read(selectedAnnotationProvider), a.id);
    expect(c.read(annotationToolProvider), AnnotationTool.select);
  });

  testWidgets('a box dragged off the page stops at its edge', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addRect);
    await tester.dragFrom(const Offset(300, 300), const Offset(250, 250));
    await tester.pump();

    final a = c.read(annotationsProvider).single;
    expect(a, isA<RectAnnotation>());
    expect([a.rect.x, a.rect.y, a.rect.width, a.rect.height], [150, 150, 50, 50]);
  });

  testWidgets('a plain tap still places a box', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addHighlight);
    await tester.tapAt(const Offset(40, 40));
    await tester.pump();
    expect(c.read(annotationsProvider), hasLength(1));
  });
}
