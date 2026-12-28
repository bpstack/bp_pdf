import 'dart:async';
import 'dart:io';

import 'package:bp_pdf/core/result/result.dart';
import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/domain/entities/page_rect.dart';
import 'package:bp_pdf/features/annotation/presentation/providers/annotation_providers.dart';
import 'package:bp_pdf/features/annotation/presentation/widgets/properties_panel.dart';
import 'package:bp_pdf/features/export/presentation/providers/export_providers.dart';
import 'package:bp_pdf/features/pdf_viewer/domain/entities/pdf_failure.dart';
import 'package:bp_pdf/features/pdf_viewer/domain/entities/pdf_session.dart';
import 'package:bp_pdf/features/pdf_viewer/domain/repositories/pdf_repository.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/viewer_controller_provider.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/viewer_state_providers.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/screens/viewer_screen.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/widgets/page_navigation_bar.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/widgets/thumbnail_rail.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/widgets/zoom_controls.dart';
import 'package:bp_pdf/features/project/domain/entities/edit_project.dart';
import 'package:bp_pdf/features/project/domain/usecases/list_projects.dart';
import 'package:bp_pdf/features/project/presentation/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart' show PdfViewerController;

const _session = PdfSession(
  sourceName: 'informe_con_un_nombre_bastante_largo.pdf',
  pageCount: 1,
  pages: [PdfPageInfo(pageNumber: 1, widthPoints: 595, heightPoints: 842)],
);

const _text = Annotation.text(
  id: 't',
  pageNumber: 1,
  rect: PageRect(x: 10, y: 10, width: 0, height: 0),
  text: 'Hola',
  fontFamily: 'Roboto',
  fontSize: 14,
  colorArgb: 0xFF000000,
);

class _Recents extends Fake implements ListProjects {
  _Recents(this.count);
  final int count;

  @override
  Future<List<EditProject>> call() async => [
        for (var i = 0; i < count; i++)
          EditProject(
            id: '$i',
            name: 'informe $i.pdf',
            savedAt: DateTime(2026, 12, 26),
            pageCount: 1,
            pdfPath: 'C:/una/carpeta/con/una/ruta/bastante/larga/$i.pdf',
            projectJsonPath: '',
          ),
      ];
}

class _OneRecent extends Fake implements ListProjects {
  _OneRecent(this.project);
  final EditProject project;

  @override
  Future<List<EditProject>> call() async => [project];
}

/// Takes as long as [done] to open anything.
class _SlowRepository extends Fake implements PdfRepository {
  final done = Completer<void>();
  int calls = 0;

  @override
  Future<Result<PdfSession>> openPdfFromPath(String path,
      {String? displayName, String? projectId}) async {
    calls++;
    await done.future;
    return const Success(_session);
  }
}

/// Notes what it is asked to open and refuses it.
class _Repository extends Fake implements PdfRepository {
  final opened = <String>[];

  @override
  Future<Result<PdfSession>> openPdfFromPath(String path,
      {String? displayName, String? projectId}) async {
    opened.add(path);
    return const Failure(PdfInvalidFile('no es un PDF'));
  }
}

void main() {
  Future<ProviderContainer> pumpScreen(WidgetTester tester, Size size,
      {List<Override> overrides = const []}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: [
      listProjectsUseCaseProvider.overrideWithValue(_Recents(0)),
      ...overrides,
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ViewerScreen()),
    ));
    c.read(pdfSessionProvider.notifier).set(_session);
    c.read(annotationsProvider.notifier).addLocal(_text);
    c.read(selectedAnnotationProvider.notifier).set('t');
    await tester.pump();
    return c;
  }

  // The viewer's loading spinner never stops, so pumpAndSettle would time out.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  for (final size in const [
    Size(701, 500),
    Size(999, 600),
    Size(1000, 600),
    Size(1280, 720),
  ]) {
    testWidgets('fits a ${size.width}x${size.height} window', (tester) async {
      await pumpScreen(tester, size);
      expect(tester.takeException(), isNull);
    }, variant: windows);
  }

  testWidgets('fits a phone with every tool visible', (tester) async {
    await pumpScreen(tester, const Size(360, 740));
    expect(tester.takeException(), isNull);
    for (final label in ['Mover', 'Texto', 'Tapar', 'Dibujar', 'Resaltar']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.getRect(find.byIcon(Icons.delete_outline)).right,
        lessThanOrEqualTo(360));
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    // The properties button must not cover the zoom controls.
    expect(
      tester
          .getRect(find.byType(FloatingActionButton))
          .overlaps(tester.getRect(find.byIcon(Icons.fit_screen))),
      isFalse,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('100 % is the real size of the page', (tester) async {
    // A 72-point inch takes 96 logical pixels on desktop.
    expect(ZoomControls.fromPercent(100) * 72, closeTo(96, 0.001));
    expect(ZoomControls.toPercent(ZoomControls.fromPercent(150)), 150);
  }, variant: windows);

  testWidgets('closing the window asks only while there are changes',
      (tester) async {
    const channel = MethodChannel('bp_pdf/window');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add('${call.method} ${call.arguments}');
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final c = await pumpScreen(tester, const Size(1280, 720));
    expect(calls, ['setConfirmClose true']);

    Future<void> pressClose() async {
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('closeRequested')),
        (_) {},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await pressClose();
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, hasLength(1));

    await pressClose();
    await tester.tap(find.text('Descartar'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls.last, 'close null');

    c.read(annotationsProvider.notifier).undoAnnotations();
    await tester.pump();
    expect(calls.last, 'setConfirmClose false');
  }, variant: windows);

  testWidgets('tapping a tool label toggles the tool', (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    await tester.tap(find.text('Resaltar'));
    expect(c.read(annotationToolProvider), AnnotationTool.addHighlight);
    await tester.tap(find.text('Resaltar'));
    expect(c.read(annotationToolProvider), AnnotationTool.select);
  }, variant: windows);

  testWidgets('a phone in landscape shares instead of saving', (tester) async {
    await pumpScreen(tester, const Size(834, 375));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.byIcon(Icons.save_outlined), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final size in const [Size(360, 740), Size(834, 375), Size(1280, 720)]) {
    testWidgets('the start screen lists five recents at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          listProjectsUseCaseProvider.overrideWithValue(_Recents(7)),
        ],
        child: const MaterialApp(home: ViewerScreen()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('informe'), findsNWidgets(5));

      await tester.ensureVisible(find.text('Ver todos'));
      await tester.tap(find.text('Ver todos'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Quitar de la lista'), findsWidgets);
    });
  }

  testWidgets('Supr, Ctrl+Z and Ctrl+Y work without focus', (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(c.read(annotationsProvider), isEmpty);

    Future<void> ctrl(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    await ctrl(LogicalKeyboardKey.keyZ);
    expect(c.read(annotationsProvider), hasLength(1));
    await ctrl(LogicalKeyboardKey.keyY);
    expect(c.read(annotationsProvider), isEmpty);
  }, variant: windows);

  testWidgets('Esc leaves the tool first and then the selection',
      (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    await tester.tap(find.text('Tapar'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(c.read(annotationToolProvider), AnnotationTool.select);
    expect(c.read(selectedAnnotationProvider), 't');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(c.read(selectedAnnotationProvider), isNull);
  }, variant: windows);

  testWidgets('a selected text is recoloured and rewritten from its panel',
      (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    TextAnnotation text() => c.read(annotationsProvider).single as TextAnnotation;
    await tester.tap(find.byTooltip('Rojo'));
    await tester.pump();
    expect(text().colorArgb, 0xFFE53935);

    await tester.tap(find.text('Editar texto'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Hola'), 'Adiós');
    await tester.tap(find.text('Aceptar'));
    await settle(tester);
    expect(text().text, 'Adiós');
  }, variant: windows);

  testWidgets('the phone sheet leaves most of the page visible',
      (tester) async {
    await pumpScreen(tester, const Size(360, 740));
    await settle(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(370));
    expect(find.text('Editar texto'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('changing the font size is a single undo step', (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    final field = find.descendant(
        of: find.widgetWithText(Row, 'Tamaño'), matching: find.byType(TextField));
    await tester.enterText(field, '20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect((c.read(annotationsProvider).single as TextAnnotation).fontSize, 20);
    c.read(annotationsProvider.notifier).undoAnnotations();
    expect((c.read(annotationsProvider).single as TextAnnotation).fontSize, 14);
  }, variant: windows);

  testWidgets('pending changes show a dot and ask before opening another PDF',
      (tester) async {
    await pumpScreen(tester, const Size(1280, 720));
    expect(find.textContaining('• informe'), findsOneWidget);
    await tester.tap(find.text('Abrir PDF'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cambios sin guardar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 300));
  }, variant: windows);

  testWidgets('Ctrl+Mayús+Z redoes', (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    c.read(annotationsProvider.notifier).undoAnnotations();
    expect(c.read(annotationsProvider), isEmpty);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(c.read(annotationsProvider), hasLength(1));
  }, variant: windows);

  testWidgets('Ctrl+S includes a font size still being typed', (tester) async {
    List<Annotation>? saved;
    final c = await pumpScreen(tester, const Size(1280, 720), overrides: [
      // Asked for right before writing: what is on the page now is what is saved.
      savePathPickerProvider.overrideWith((ref) => (_) async {
            saved = ref.read(annotationsProvider);
            return null;
          }),
    ]);
    final field = find.descendant(
        of: find.widgetWithText(Row, 'Tamaño'), matching: find.byType(TextField));
    await tester.enterText(field, '20');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect((saved!.single as TextAnnotation).fontSize, 20);
    expect((c.read(annotationsProvider).single as TextAnnotation).fontSize, 20);
  }, variant: windows);

  // On Linux the system dialog gets the key release, so Flutter still counts the
  // key as held and reports the next press as a repeat.
  testWidgets('Ctrl+S works again after a dialog took the key release',
      (tester) async {
    var asked = 0;
    await pumpScreen(tester, const Size(1280, 720), overrides: [
      savePathPickerProvider.overrideWithValue((_) async {
        asked++;
        return null;
      }),
    ]);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(asked, 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(asked, 2);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('holding Ctrl+S asks for the name only once', (tester) async {
    var asked = 0;
    final dialog = Completer<String?>();
    await pumpScreen(tester, const Size(1280, 720), overrides: [
      savePathPickerProvider.overrideWithValue((_) {
        asked++;
        return dialog.future;
      }),
    ]);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    dialog.complete(null);
    await tester.pump();
    expect(asked, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('the thumbnails follow the current page', (tester) async {
    final c = await pumpScreen(tester, const Size(1280, 720));
    c.read(pdfSessionProvider.notifier).set(PdfSession(
          sourceName: 'largo.pdf',
          pageCount: 60,
          pages: [
            for (var i = 1; i <= 60; i++)
              PdfPageInfo(pageNumber: i, widthPoints: 595, heightPoints: 842),
          ],
        ));
    await settle(tester);
    final rail = find.byType(ThumbnailRail);
    Finder thumb(int n) => find.descendant(of: rail, matching: find.text('$n'));
    expect(thumb(1), findsOneWidget);
    expect(thumb(42), findsNothing);

    for (final page in [42, 60, 1]) {
      c.read(currentPageProvider.notifier).set(page);
      await settle(tester);
      final label = tester.getRect(thumb(page));
      expect(tester.getRect(rail).contains(label.center), isTrue,
          reason: 'page $page');
    }
  }, variant: windows);

  testWidgets('a page that does not exist is reported, not ignored',
      (tester) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(viewerControllerProvider.notifier).set(PdfViewerController());
    c.read(currentPageProvider.notifier).set(2);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
          home: Scaffold(body: PageNavigationBar(totalPages: 5))),
    ));
    await tester.tap(find.text('2 / 5'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '9');
    await tester.tap(find.text('Ir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escribe un número'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('the zoom accepts a decimal comma', (tester) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(viewerControllerProvider.notifier).set(PdfViewerController());
    c.read(currentZoomProvider.notifier).set(1);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: ZoomControls())),
    ));
    await tester.enterText(find.byType(TextField), '87,5');
    expect(find.text('87,5'), findsOneWidget);
  });

  testWidgets('tapping a recent twice opens it once and stays in the app',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('bp_pdf_recent');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pdf = File('${dir.path}/a.pdf')..writeAsStringSync('');
    final json = File('${dir.path}/project.json')
      ..writeAsStringSync('{"annotations":[]}');
    final repo = _SlowRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        listProjectsUseCaseProvider.overrideWithValue(_OneRecent(EditProject(
          id: '1',
          name: 'a.pdf',
          savedAt: DateTime(2026),
          pageCount: 1,
          pdfPath: pdf.path,
          projectJsonPath: json.path,
        ))),
        pdfRepositoryProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(home: ViewerScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('a.pdf'));
    await tester.pump();
    await tester.tap(find.text('a.pdf'));
    await tester.pump();
    repo.done.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ViewerScreen), findsOneWidget);
    expect(repo.calls, 1);
  }, variant: windows);

  testWidgets('system buttons at the sides cover neither panel nor thumbnails',
      (tester) async {
    // A phone in landscape: the buttons are on the left or on the right.
    for (final (left, right) in [(0.0, 48.0), (48.0, 0.0)]) {
      tester.view.padding = FakeViewPadding(left: left, right: right);
      final c = await pumpScreen(tester, const Size(900, 400));
      c.read(pdfSessionProvider.notifier).set(_session);
      c.read(annotationToolProvider.notifier).toggle(AnnotationTool.addHighlight);
      await tester.pump();
      expect(tester.getRect(find.byType(PropertiesPanel)).right,
          lessThanOrEqualTo(900 - right));
      expect(tester.getRect(find.byType(ThumbnailRail)).left,
          greaterThanOrEqualTo(left));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a file passed by "Open with" is opened on start',
      (tester) async {
    final repo = _Repository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        listProjectsUseCaseProvider.overrideWithValue(_Recents(0)),
        launchFileProvider.overrideWithValue(r'C:\docs\informe.pdf'),
        pdfRepositoryProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(home: ViewerScreen()),
    ));
    await settle(tester);
    expect(repo.opened, [r'C:\docs\informe.pdf']);
    expect(find.textContaining('no es un PDF'), findsOneWidget);
  }, variant: windows);
}
