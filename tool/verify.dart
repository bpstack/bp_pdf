// Every check the project requires, in one command. CI runs this same file:
//
//   dart run tool/verify.dart
//
// It builds for the system it runs on; Android is not included.
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  await _step('Dependencies match pubspec.lock',
      ['flutter', 'pub', 'get', '--enforce-lockfile']);

  final before = _generatedCode();
  await _step('Generate code', ['dart', 'run', 'build_runner', 'build']);
  final after = _generatedCode();
  final stale = {...before.keys, ...after.keys}
      .where((path) => before[path] != after[path])
      .toList();
  if (stale.isNotEmpty) {
    _fail('Generated code was out of date. It is now regenerated; review and '
        'commit it:\n  ${stale.join('\n  ')}');
  }

  // Neither writes anything the other reads. The build waits: it replaces the
  // pdfium library that the tests load.
  await Future.wait([
    _step('Analyze', ['flutter', 'analyze', '--no-pub']),
    _step('Test', ['flutter', 'test', '--no-pub']),
  ]);

  final system = Platform.operatingSystem;
  if (system != 'windows' && system != 'linux') {
    _fail('No build defined for $system.');
  }
  await _step('Build for $system',
      ['flutter', 'build', system, '--release', '--no-pub']);

  stdout.writeln('\nverify: everything passed');
}

/// Contents of the generated files, whatever line endings git gave them.
Map<String, String> _generatedCode() => {
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            (file.path.endsWith('.g.dart') ||
                file.path.endsWith('.freezed.dart')))
          file.path: file.readAsStringSync().replaceAll('\r\n', '\n'),
    };

/// Runs [command] and prints its output in one piece once it ends, so that two
/// steps running at once do not mix. Stops everything if it fails.
Future<void> _step(String name, List<String> command) async {
  final watch = Stopwatch()..start();
  // On Windows flutter and dart are .bat files, which need a shell.
  final process = await Process.start(command.first, command.sublist(1),
      runInShell: Platform.isWindows);
  final output = StringBuffer();
  const decoder = Utf8Decoder(allowMalformed: true);
  await Future.wait([
    process.stdout.transform(decoder).forEach(output.write),
    process.stderr.transform(decoder).forEach(output.write),
  ]);
  final code = await process.exitCode;
  stdout.writeln('\n=== $name (${watch.elapsed.inSeconds} s)\n$output');
  if (code != 0) _fail('$name failed: ${command.join(' ')}');
}

Never _fail(String message) {
  stdout.writeln('\nverify: $message');
  exit(1);
}
