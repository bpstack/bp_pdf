import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/domain/entities/page_rect.dart';
import 'package:bp_pdf/features/annotation/presentation/providers/annotation_providers.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/annotation_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets('resizing stops at the edge of the page', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.select);
    c.read(annotationsProvider.notifier).addLocal(const Annotation.rect(
          id: 'r',
          pageNumber: 1,
          rect: PageRect(x: 100, y: 100, width: 50, height: 50),
          colorArgb: 0xFFFFFFFF,
        ));
    c.read(selectedAnnotationProvider.notifier).set('r');
    await tester.pump();
    // The handle sits on the bottom-right corner: (150, 150) pt, 300 px.
    await tester.dragFrom(const Offset(300, 300), const Offset(280, 280));
    await tester.pump();

    final rect = c.read(annotationsProvider).single.rect;
    expect(rect.width, greaterThan(50));
    expect(rect.x + rect.width, lessThanOrEqualTo(200));
    expect(rect.y + rect.height, lessThanOrEqualTo(200));
  });

  testWidgets('a tap with the drawing tool leaves a dot', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addStroke);
    await tester.tapAt(const Offset(100, 60));
    await tester.pump();

    final a = c.read(annotationsProvider).single as StrokeAnnotation;
    expect(a.points.first.x, closeTo(50, 0.1));
    expect(a.points.first.y, closeTo(30, 0.1));
    expect(a.points.length, greaterThanOrEqualTo(2));
  });

  testWidgets('a long text stays inside the page', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addText);
    await tester.tapAt(const Offset(380, 60));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),
        'Una frase bastante más larga que el ancho de la página de prueba');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();

    expect(c.read(annotationsProvider), hasLength(1));
    final box = tester.getRect(find.textContaining('Una frase'));
    expect(box.left, greaterThanOrEqualTo(0));
    expect(box.right, lessThanOrEqualTo(400));
  });

  testWidgets('clicking outside the text dialog keeps what was typed',
      (tester) async {
    await pumpLayer(tester, AnnotationTool.addText);
    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'A medias');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('A medias'), findsOneWidget);
  });

  testWidgets('Ctrl+Enter accepts the text', (tester) async {
    final c = await pumpLayer(tester, AnnotationTool.addText);
    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect((c.read(annotationsProvider).single as TextAnnotation).text, 'Hola');
  });
}
