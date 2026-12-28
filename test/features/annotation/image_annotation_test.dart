import 'dart:typed_data';

import 'package:bp_pdf/features/annotation/data/repositories/annotation_store_impl.dart';
import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/domain/entities/page_rect.dart';
import 'package:bp_pdf/features/annotation/presentation/providers/annotation_providers.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/annotation_layer.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/properties_panel.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/tool_panel.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import 'package:bp_pdf/services/image_loader/image_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../fixtures/fixed_file_service.dart';
import '../../support/make_png.dart';

class _Page extends Fake implements PdfPage {
  @override
  int get pageNumber => 1;
  @override
  double get width => 300;
  @override
  double get height => 300;
}

void main() {
  // A 300 pt page shown at 600 px: one point is two pixels.
  Future<ProviderContainer> pump(WidgetTester tester, {Uint8List? file}) async {
    final c = ProviderContainer(overrides: [
      fileServiceProvider.overrideWithValue(FixedFileService(null, image: file)),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        home: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(
                  dimension: 600, child: AnnotationLayer(page: _Page())),
              const ToolPanel(),
              const Expanded(child: PropertiesPanel(fillWidth: true)),
            ],
          ),
        ),
      ),
    ));
    return c;
  }

  Future<LoadedImage> picture(WidgetTester tester, int w, int h) async =>
      (await tester.runAsync(() async => loadImage(await makePng(w, h))))!;

  Future<ImageAnnotation> place(
      WidgetTester tester, ProviderContainer c, LoadedImage image, Offset at) async {
    c.read(pendingImageProvider.notifier).set(image);
    c.read(annotationToolProvider.notifier).set(AnnotationTool.addImage);
    await tester.pump();
    await tester.tapAt(at);
    await tester.pump();
    return c.read(annotationsProvider).single as ImageAnnotation;
  }

  List<double> box(Annotation a) =>
      [a.rect.x, a.rect.y, a.rect.width, a.rect.height];

  testWidgets('it lands centred on the tap, a third of the page wide',
      (tester) async {
    final c = await pump(tester);
    final a = await place(
        tester, c, await picture(tester, 40, 20), const Offset(300, 300));
    expect(box(a), [100, 125, 100, 50]);
    expect(c.read(selectedAnnotationProvider), a.id);
    expect(c.read(annotationToolProvider), AnnotationTool.select);
  });

  testWidgets('it stays inside the page when tapped at a corner',
      (tester) async {
    final c = await pump(tester);
    final a = await place(
        tester, c, await picture(tester, 40, 20), const Offset(598, 598));
    expect(box(a), [200, 250, 100, 50]);
  });

  testWidgets('a very tall one takes at most half of the page', (tester) async {
    final c = await pump(tester);
    final a = await place(
        tester, c, await picture(tester, 10, 100), const Offset(300, 300));
    expect(a.rect.height, 150);
    expect(a.rect.width, closeTo(15, 1e-9));
  });

  testWidgets('resizing keeps the proportions and stops at the page edge',
      (tester) async {
    final c = await pump(tester);
    final image = await picture(tester, 40, 20);
    await place(tester, c, image, const Offset(300, 300));
    // The handle sits on the bottom-right corner, (200, 175) pt.
    await tester.timedDragFrom(const Offset(400, 350), const Offset(60, 5),
        const Duration(milliseconds: 300));
    await tester.pump();
    var r = c.read(annotationsProvider).single.rect;
    expect(r.width, greaterThan(100));
    expect(r.width / r.height, closeTo(2, 1e-6));

    await tester.timedDragFrom(Offset((r.x + r.width) * 2, (r.y + r.height) * 2),
        const Offset(900, 900), const Duration(milliseconds: 300));
    await tester.pump();
    r = c.read(annotationsProvider).single.rect;
    expect(r.width, closeTo(200, 1e-6), reason: 'from x = 100 to the edge');
    expect(r.height, closeTo(100, 1e-6));
  });

  testWidgets('it can be moved, and undone', (tester) async {
    final c = await pump(tester);
    await place(tester, c, await picture(tester, 40, 20), const Offset(300, 300));
    await tester.timedDragFrom(const Offset(300, 300), const Offset(-900, -900),
        const Duration(milliseconds: 300));
    await tester.pump();
    expect(box(c.read(annotationsProvider).single), [0, 0, 100, 50]);
    c.read(annotationsProvider.notifier).undoAnnotations();
    expect(box(c.read(annotationsProvider).single), [100, 125, 100, 50]);
  });

  testWidgets('its background can be removed, brought back and undone',
      (tester) async {
    final c = await pump(tester);
    final before = await place(
        tester, c, await picture(tester, 40, 20), const Offset(300, 300));
    ImageAnnotation now() => c.read(annotationsProvider).single as ImageAnnotation;
    expect(before.removeBackground, isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(now().removeBackground, isTrue);
    expect(now().pngBase64, before.pngBase64, reason: 'the original is kept');

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(now(), before);
    c.read(annotationsProvider.notifier).undoAnnotations();
    expect(now().removeBackground, isTrue);
  });

  testWidgets('its opacity is set from the panel', (tester) async {
    final c = await pump(tester);
    await place(tester, c, await picture(tester, 40, 20), const Offset(300, 300));
    await tester.drag(find.byType(Slider), const Offset(-500, 0));
    await tester.pump();
    expect((c.read(annotationsProvider).single as ImageAnnotation).opacity, 0.05);
    expect(tester.widget<Image>(find.byType(Image)).opacity?.value, 0.05);
  });

  testWidgets('the button asks for a file and arms the tool', (tester) async {
    final file = await tester.runAsync(() => makePng(40, 20));
    final c = await pump(tester, file: file);
    await tester.runAsync(() async {
      await tester.tap(find.text('Imagen'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(c.read(annotationToolProvider), AnnotationTool.addImage);
    expect(c.read(pendingImageProvider)?.width, 40);
  });

  testWidgets('cancelling the file dialog changes nothing', (tester) async {
    final c = await pump(tester);
    await tester.tap(find.text('Imagen'));
    await tester.pumpAndSettle();
    expect(c.read(annotationToolProvider), AnnotationTool.select);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('an unreadable file is explained', (tester) async {
    final c = await pump(tester, file: Uint8List.fromList([1, 2, 3]));
    await tester.runAsync(() async {
      await tester.tap(find.text('Imagen'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(c.read(annotationToolProvider), AnnotationTool.select);
    expect(find.textContaining('No se pudo abrir la imagen'), findsOneWidget);
  });

  test('it survives being saved in Recents', () {
    const a = Annotation.image(
      id: 'i',
      pageNumber: 3,
      rect: PageRect(x: 1.5, y: 2.5, width: 30, height: 40),
      pngBase64: 'iVBORw0KGgo=',
      opacity: 0.3,
      removeBackground: true,
    );
    final json = (AnnotationStoreImpl()..add(a)).toJson();
    expect((AnnotationStoreImpl()..loadFromJson(json)).listAll(), [a]);
  });
}
