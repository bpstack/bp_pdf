import 'dart:io';

import 'package:bp_pdf/features/export/data/repositories/pdf_printer_impl.dart';
import 'package:bp_pdf/features/pdf_viewer/data/datasources/pdfrx_data_source.dart';
import 'package:bp_pdf/features/pdf_viewer/data/repositories/pdf_repository_impl.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/init_pdfium.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initPdfium);

  group('fitToPaper', () {
    // A4 at 300 dpi with ~4 mm of unprintable border.
    PaperFit fit(double w, double h) => fitToPaper(
          pageWidth: w,
          pageHeight: h,
          paperWidth: 2380,
          paperHeight: 3407,
          dpiX: 300,
          dpiY: 300,
        );

    test('shrinks to the printable area keeping proportions', () {
      final f = fit(612, 792); // Letter
      expect(f.width, lessThanOrEqualTo(2380));
      expect(f.height, lessThanOrEqualTo(3407));
      expect(f.width / f.height, closeTo(612 / 792, 0.001));
      expect(f.rotated, isFalse);
    });

    test('small pages keep their size and are centred', () {
      final f = fit(144, 288);
      expect((f.width, f.height), (600, 1200));
      expect((f.x, f.y), (890, 1103));
    });

    test('landscape pages are turned on portrait paper', () {
      final f = fit(842, 595);
      expect(f.rotated, isTrue);
      expect(f.height, greaterThan(f.width));
    });
  });

  group('WindowsPdfPrinter', () {
    const channel = MethodChannel('bp_pdf/print');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> calls;
    Map<String, int>? job;
    var failPage = false;

    setUp(() {
      calls = [];
      failPage = false;
      job = {
        'width': 595, 'height': 842, 'dpiX': 72, 'dpiY': 72, 'from': 2, 'to': 3, //
      };
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'page') {
          final args = call.arguments as Map;
          expect((args['pixels'] as Uint8List).length,
              (args['pixelWidth'] as int) * (args['pixelHeight'] as int) * 4);
          if (failPage) throw PlatformException(code: 'print');
        }
        return call.method == 'begin' ? job : null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<bool> run() async => const WindowsPdfPrinter().print(
          bytes: await File('test/fixtures/multipage.pdf').readAsBytes(),
          name: 'x',
        );

    test('prints only the chosen range', () async {
      expect(await run(), isTrue);
      expect(calls, ['begin', 'page', 'page', 'end']);
    });

    test('cancelling prints nothing', () async {
      job = null;
      expect(await run(), isFalse);
      expect(calls, ['begin']);
    });

    test('a failed page aborts the job', () async {
      failPage = true;
      await expectLater(run(), throwsA(isA<PlatformException>()));
      expect(calls, ['begin', 'page', 'abort']);
    });
  });

  test('a damaged file is not reported as password protected', () async {
    final result = await PdfRepositoryImpl(PdfrxDataSource()).openPdfFromBytes(
      Uint8List.fromList('esto no es un pdf'.codeUnits),
      displayName: 'malo.pdf',
    );
    result.when(
      success: (_) => fail('should not open'),
      failure: (e) => expect(e.toString(), contains('dañado')),
    );
  });
}
