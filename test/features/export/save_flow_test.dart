import 'dart:convert';
import 'dart:io';

import 'package:bp_pdf/features/annotation/domain/entities/annotation.dart';
import 'package:bp_pdf/features/annotation/domain/entities/page_rect.dart';
import 'package:bp_pdf/features/annotation/presentation/providers/annotation_providers.dart';
import 'package:bp_pdf/features/export/presentation/providers/export_providers.dart';
import 'package:bp_pdf/features/pdf_viewer/data/datasources/pdfrx_data_source.dart';
import 'package:bp_pdf/features/pdf_viewer/data/repositories/pdf_repository_impl.dart';
import 'package:bp_pdf/features/pdf_viewer/domain/entities/pdf_failure.dart';
import 'package:bp_pdf/features/pdf_viewer/presentation/providers/pdf_session_provider.dart';
import 'package:bp_pdf/features/project/data/repositories/project_repository_impl.dart';
import 'package:bp_pdf/features/project/presentation/providers/project_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../support/init_pdfium.dart';

Annotation _rect(String id) => Annotation.rect(
      id: id,
      pageNumber: 1,
      rect: const PageRect(x: 10, y: 10, width: 50, height: 50),
      colorArgb: 0xFF000000,
    );

/// pdfrx reports a file it cannot read as a password problem.
class _UnreadableSource extends Fake implements PdfrxDataSource {
  @override
  Future<PdfDocument> openFromPath(String path,
      {PdfPasswordProvider? passwordProvider}) async {
    await File(path).delete();
    throw const PdfPasswordException('no password');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late String original;
  late ProviderContainer c;
  late List<String> asked;
  String? answer;
  String? documents;
  var hasDocuments = true;

  setUpAll(initPdfium);

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    dir = await Directory.systemTemp.createTemp('bp_pdf_save');
    original = p.join(dir.path, 'informe.pdf');
    // Projects go to a throwaway "Documents" folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => call.method == 'getApplicationDocumentsDirectory'
                ? (hasDocuments ? documents : null)
                : documents);
    documents = p.join(dir.path, 'docs');
    hasDocuments = true;
    await File('test/fixtures/sample.pdf').copy(original);
    asked = [];
    answer = p.join(dir.path, 'copia.pdf');
    c = ProviderContainer(overrides: [
      savePathPickerProvider.overrideWithValue((name) async {
        asked.add(name);
        return answer;
      }),
    ]);
    final result =
        await c.read(pdfRepositoryProvider).openPdfFromPath(original);
    c.read(pdfSessionProvider.notifier).set(result.valueOrNull!);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await c.read(pdfRepositoryProvider).close();
    c.dispose();
    await dir.delete(recursive: true);
  });

  ExportNotifier exporter() => c.read(exportProvider.notifier);
  AnnotationsNotifier annotations() => c.read(annotationsProvider.notifier);

  test('asks once, then keeps updating the same file', () async {
    expect(c.read(canSaveFileProvider), isFalse);
    annotations().addLocal(_rect('a'));
    expect(c.read(canSaveFileProvider), isTrue);
    expect(c.read(hasUnsavedChangesProvider), isTrue);

    expect(await exporter().save(dpi: 72), isTrue);
    expect(c.read(exportProvider).hasError, isFalse);
    expect(asked, ['informe_anotado.pdf']);
    expect(c.read(canSaveFileProvider), isFalse);
    expect(c.read(hasUnsavedChangesProvider), isFalse);
    final first = await File(answer!).readAsBytes();

    annotations().addLocal(_rect('b'));
    expect(await exporter().save(dpi: 72), isTrue);
    expect(asked, hasLength(1));
    expect(await File(answer!).readAsBytes(), isNot(first));

    expect(await exporter().save(saveAs: true, dpi: 72), isTrue);
    expect(asked, hasLength(2));
    expect(dir.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
  });

  test('a saved document shows up once in the projects list', () async {
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    annotations().addLocal(_rect('b'));
    await exporter().save(dpi: 72);

    expect(exporter().addedToRecents, isTrue);
    final project = (await c.read(projectsProvider.future)).single;
    expect(project.name, 'informe.pdf');

    // Reopening it brings the annotations back, still editable.
    annotations().clearAll();
    await c.read(projectsProvider.notifier).openProject(project);
    expect(c.read(annotationsProvider).map((a) => a.id), ['a', 'b']);
  });

  test('the PDF counts as saved even if the project cannot be', () async {
    await File(documents!).writeAsString('a file where a folder should be');
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    expect(c.read(exportProvider).hasError, isFalse);
    expect(File(answer!).existsSync(), isTrue);
    expect(exporter().addedToRecents, isFalse);
    expect(c.read(hasUnsavedChangesProvider), isFalse);
  });

  test('recents remember the path of the PDF, without copying it', () async {
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    final recent = (await c.read(projectsProvider.future)).single;
    expect(p.equals(recent.pdfPath, original), isTrue);
    expect(recent.isAvailable, isTrue);
    final copies = Directory(documents!)
        .listSync(recursive: true)
        .where((f) => f.path.endsWith('.pdf'));
    expect(copies, isEmpty);

    // Removing it from the list keeps the file and the open document.
    await c.read(projectsProvider.notifier).deleteProject(recent);
    expect(await c.read(projectsProvider.future), isEmpty);
    expect(File(original).existsSync(), isTrue);
    expect(c.read(pdfSessionProvider), isNotNull);
  });

  test('the saved PDF leads back to its editable annotations', () async {
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    final notifier = c.read(projectsProvider.notifier);
    expect((await notifier.findBySavedPath(answer!))?.name, 'informe.pdf');
    expect(await notifier.findBySavedPath(original), isNull);

    // Changed by another program: its contents win over our annotations.
    await File(answer!).writeAsString('otro', mode: FileMode.append);
    expect(await notifier.findBySavedPath(answer!), isNull);
  });

  test('a moved PDF is flagged and leaves the open document alone', () async {
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    await c.read(pdfRepositoryProvider).openPdfFromPath(answer!);
    await File(original).rename(p.join(dir.path, 'movido.pdf'));

    await c.read(projectsProvider.notifier).refresh();
    final recent = (await c.read(projectsProvider.future)).single;
    expect(recent.isAvailable, isFalse);
    await expectLater(
        c.read(projectsProvider.notifier).openProject(recent), throwsStateError);
    expect(c.read(annotationsProvider), hasLength(1));
  });

  test('projects saved by v1.0.0 still open; unreadable ones are skipped',
      () async {
    Future<void> old(String id, String json) async {
      final folder = Directory(p.join(documents!, 'bp_pdf', 'projects', id));
      await folder.create(recursive: true);
      await File(original).copy(p.join(folder.path, 'document.pdf'));
      await File(p.join(folder.path, 'project.json')).writeAsString(json);
    }

    await old('viejo', '{"schema":1,"id":"viejo","name":"viejo.pdf",'
        '"savedAt":"2026-06-01T10:00:00.000Z","pageCount":1,"annotations":[]}');
    await old('roto', '');

    final recent = (await c.read(projectsProvider.future)).single;
    expect(recent.name, 'viejo.pdf');
    await c.read(projectsProvider.notifier).openProject(recent);
    expect(c.read(pdfSessionProvider)!.projectId, 'viejo');

    // Saving again updates that same entry.
    annotations().addLocal(_rect('a'));
    await c.read(projectsProvider.notifier).saveCurrentSession();
    expect((await c.read(projectsProvider.future)).single.id, 'viejo');
  });

  test('changes made while saving stay pending', () async {
    annotations().addLocal(_rect('a'));
    var edited = false;
    c.listen(exportProvider, (_, s) {
      if (edited || s.progress == null) return;
      edited = true;
      annotations().addLocal(_rect('b'));
    });
    await exporter().save(dpi: 72);
    expect(edited, isTrue);
    expect(c.read(hasUnsavedChangesProvider), isTrue);
    expect(c.read(canSaveFileProvider), isTrue);

    // The entry matches the PDF it goes with, which does not have the second.
    final entry =
        await c.read(projectsProvider.notifier).findBySavedPath(answer!);
    await c.read(projectsProvider.notifier).openProject(entry!);
    expect(c.read(annotationsProvider).map((a) => a.id), ['a']);
  });

  test('recents work on a Linux without a "Documents" folder', () async {
    hasDocuments = false;
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    expect(exporter().addedToRecents, isTrue);
    expect(await c.read(projectsProvider.future), hasLength(1));
  });

  test('a file that cannot be read is a failure, not an exception', () async {
    final locked = await File(original).copy(p.join(dir.path, 'ocupado.pdf'));
    final result = await PdfRepositoryImpl(_UnreadableSource())
        .openPdfFromPath(locked.path);
    result.when(
      success: (_) => fail('expected failure'),
      failure: (e) => expect(e, isA<PdfIoError>()),
    );
  });

  test('cancelling the dialog saves nothing', () async {
    annotations().addLocal(_rect('a'));
    answer = null;
    expect(await exporter().save(dpi: 72), isFalse);
    expect(c.read(hasUnsavedChangesProvider), isTrue);
    expect(dir.listSync(), hasLength(1));
  });

  test('never overwrites the original', () async {
    final before = await File(original).readAsBytes();
    annotations().addLocal(_rect('a'));
    answer = original;
    await exporter().save(dpi: 72);
    expect(c.read(exportProvider).hasError, isTrue);
    expect(await File(original).readAsBytes(), before);
    expect(c.read(hasUnsavedChangesProvider), isTrue);
  });

  test('recognises the original by content when working on a copy', () async {
    final copy = p.join(dir.path, 'document.pdf');
    await File(original).copy(copy);
    await expectLater(
      resolveExportPath(original, sourcePath: copy),
      throwsStateError,
    );
  });

  test('adds .pdf, but not over an existing file', () async {
    expect(await resolveExportPath(p.join(dir.path, 'nuevo')),
        p.join(dir.path, 'nuevo.pdf'));
    await expectLater(
      resolveExportPath(p.join(dir.path, 'informe')),
      throwsStateError,
    );
  });

  test('suggested names', () {
    expect(suggestedExportName('informe.PDF'), 'informe_anotado.pdf');
    expect(suggestedExportName('informe_anotado.pdf'), 'informe_anotado_2.pdf');
    expect(suggestedExportName('informe_anotado_2.pdf'), 'informe_anotado_3.pdf');
    expect(suggestedExportName('informe_anotado1.pdf'), 'informe_anotado_2.pdf');
    expect(suggestedExportName(''), 'documento_anotado.pdf');
  });

  test('undoing back to the saved state is not a pending change', () {
    annotations().addLocal(_rect('a'));
    annotations().undoAnnotations();
    expect(c.read(hasUnsavedChangesProvider), isFalse);
  });

  test('an invalid file leaves the open document usable', () async {
    final bad = File(p.join(dir.path, 'malo.pdf'));
    await bad.writeAsString('esto no es un pdf');
    final result =
        await c.read(pdfRepositoryProvider).openPdfFromPath(bad.path);
    expect(result.isFailure, isTrue);
    expect(c.read(pdfRepositoryProvider).isOpen, isTrue);
    expect(await c.read(pdfRepositoryProvider).renderThumbnail(pageNumber: 1),
        isNotNull);
  });

  test('on Android recents keep the PDF: the picked path is temporary',
      () async {
    final android = ProviderContainer(overrides: [
      projectRepositoryProvider
          .overrideWithValue(ProjectRepositoryImpl(copiesPdf: true)),
    ]);
    addTearDown(android.dispose);
    final opened =
        await android.read(pdfRepositoryProvider).openPdfFromPath(original);
    android.read(pdfSessionProvider.notifier).set(opened.valueOrNull!);
    android.read(annotationsProvider.notifier).addLocal(_rect('a'));
    await android.read(projectsProvider.notifier).saveCurrentSession();
    await android.read(pdfRepositoryProvider).close();
    await c.read(pdfRepositoryProvider).close();

    // The system empties the cache.
    await File(original).delete();
    await android.read(projectsProvider.notifier).refresh();
    final recent = (await android.read(projectsProvider.future)).single;
    expect(recent.isAvailable, isTrue);
    await android.read(projectsProvider.notifier).openProject(recent);
    expect(android.read(annotationsProvider), hasLength(1));
    await android.read(pdfRepositoryProvider).close();
  });

  test('saving reports its progress up to the last page', () async {
    final seen = <num>[];
    c.listen(exportProvider, (_, s) {
      if (s.progress != null) seen.add(s.progress!);
    });
    annotations().addLocal(_rect('a'));
    await exporter().save(dpi: 72);
    expect(seen.last, 1);
    expect(c.read(exportProvider).isLoading, isFalse);
  });

  test('on Android, entries left in the cache by v1.1.0 are rescued', () async {
    Future<File> entry(String id, String source) async {
      final folder = Directory(p.join(documents!, 'bp_pdf', 'projects', id));
      await folder.create(recursive: true);
      return File(p.join(folder.path, 'project.json')).writeAsString(jsonEncode({
        'schema': 1,
        'id': id,
        'name': '$id.pdf',
        'savedAt': '2026-12-26T22:16:00.000Z',
        'pageCount': 1,
        'sourcePath': source,
        'annotations': [_rect('a')],
      }));
    }

    final cached = await File(original).copy(p.join(dir.path, 'cache.pdf'));
    await entry('vivo', cached.path);
    await entry('perdido', p.join(dir.path, 'ya_no_esta.pdf'));
    final repo = ProjectRepositoryImpl(copiesPdf: true);
    await repo.listProjects();
    await cached.delete();

    final list = {for (final e in await repo.listProjects()) e.id: e};
    expect(list['vivo']!.isAvailable, isTrue);
    expect(await File(list['vivo']!.pdfPath).readAsBytes(),
        await File(original).readAsBytes());
    expect(await File(list['vivo']!.projectJsonPath).readAsString(),
        contains('"id":"a"'));
    expect(list['perdido']!.isAvailable, isFalse);
  });
}
