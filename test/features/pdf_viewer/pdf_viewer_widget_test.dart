import 'dart:async';

import 'package:bp_pdf/features/pdf_viewer/domain/entities/pdf_session.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/viewer_controller_provider.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/viewer_state_providers.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/widgets/pdf_viewer_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/init_pdfium.dart';

/// An engine that takes as long as [ready] to start, as on a busy computer.
class _SlowEngine extends Fake implements PdfrxEntryFunctions {
  final ready = Completer<void>();

  @override
  Future<void> init() => ready.future;
}

void main() {
  // pdfrx starts its engine once per process, so only the first viewer of this
  // file waits for it. Keep any other test in another file, or after this one.
  testWidgets('shows the page even if redrawn while pdfrx is starting',
      (tester) async {
    final container = ProviderContainer();
    await tester.runAsync(() async {
      await initPdfium();
      await container
          .read(pdfrxDataSourceProvider)
          .openFromPath('test/fixtures/multipage.pdf');
    });
    container.read(pdfSessionProvider.notifier).set(const PdfSession(
          sourceName: 'multipage.pdf',
          pageCount: 1,
          pages: [
            PdfPageInfo(pageNumber: 1, widthPoints: 612, heightPoints: 792),
          ],
        ));

    final engine = PdfrxEntryFunctions.instance;
    final slow = _SlowEngine();
    PdfrxEntryFunctions.instance = slow;
    addTearDown(() => PdfrxEntryFunctions.instance = engine);

    Future<void> draw() => tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          // Not const: the parent redraws the viewer, as ViewerScreen does.
          // ignore: prefer_const_constructors
          child: MaterialApp(home: PdfViewerWidget()),
        ));
    await draw();
    await draw();
    PdfrxEntryFunctions.instance = engine;
    slow.ready.complete();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(container.read(viewerControllerProvider)?.isReady, isTrue);
    expect(container.read(currentZoomProvider), greaterThan(0));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() async => container.dispose());
  });
}
