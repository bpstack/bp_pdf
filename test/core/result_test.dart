import 'package:flutter_test/flutter_test.dart';

import 'package:bp_pdf/core/result/result.dart';

void main() {
  group('Result', () {
    test('Success exposes value and flags', () {
      const Result<int> r = Success<int>(42);

      expect(r.isSuccess, isTrue);
      expect(r.isFailure, isFalse);
      expect(r.valueOrNull, 42);
    });

    test('Failure exposes error and flags', () {
      final Result<int> r = Failure<int>(Exception('boom'));

      expect(r.isSuccess, isFalse);
      expect(r.isFailure, isTrue);
      expect(r.valueOrNull, isNull);
    });

    test('when() dispatches to the success branch', () {
      const Result<String> r = Success<String>('doc.pdf');

      final String out = r.when(
        success: (value) => 'ok:$value',
        failure: (error) => 'err:$error',
      );

      expect(out, 'ok:doc.pdf');
    });

    test('when() dispatches to the failure branch with the original error', () {
      final error = StateError('no page');
      final Result<String> r = Failure<String>(error);

      final Object out = r.when(
        success: (value) => value,
        failure: (e) => e,
      );

      expect(out, same(error));
    });

    test('Success of nullable type keeps null as a valid value', () {
      const Result<int?> r = Success<int?>(null);

      expect(r.isSuccess, isTrue);
      expect(r.valueOrNull, isNull);
    });
  });
}
