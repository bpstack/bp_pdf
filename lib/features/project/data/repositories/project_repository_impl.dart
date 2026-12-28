import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/edit_project.dart';
import '../../domain/repositories/project_repository.dart';

/// Filesystem-backed [ProjectRepository].
///
/// One folder per document, `<root>/<uuid>/project.json`:
/// ```json
/// {
///   "schema": 1,
///   "id": "...",
///   "name": "Documento.pdf",
///   "savedAt": "2026-06-03T12:00:00.000Z",
///   "pageCount": 5,
///   "sourcePath": "C:/.../Documento.pdf",
///   "saved": {"path": "C:/.../Documento_anotado.pdf", "size": 1, "modified": 1},
///   "annotations": [...]   <- same array as AnnotationStore JSON payload
/// }
/// ```
/// Without `sourcePath` the PDF is a copy next to it, `document.pdf`: Android,
/// where the picker gives no lasting path, and projects saved by v1.0.0.
class ProjectRepositoryImpl implements ProjectRepository {
  ProjectRepositoryImpl({bool? copiesPdf})
      : _copiesPdf = copiesPdf ?? Platform.isAndroid;

  /// Android's picker only gives a path to a temporary copy in the cache, which
  /// the system can empty at any time: the PDF has to be kept here.
  final bool _copiesPdf;

  static const _uuid = Uuid();

  /// `Documents/bp_pdf/projects`: still the root on Android. On desktop only
  /// read, for v1.0.0 projects: that folder is often inside OneDrive, whose
  /// files cannot be read while it is not running.
  Future<Directory> get _documentsRoot async => Directory(p.join(
      (await getApplicationDocumentsDirectory()).path, 'bp_pdf', 'projects'));

  /// [_documentsRoot], or `null` on a Linux without a "Documents" folder.
  Future<Directory?> get _oldRoot async {
    try {
      return await _documentsRoot;
    } on MissingPlatformDirectoryException {
      return null;
    }
  }

  Future<Directory> get _root async => _copiesPdf
      ? await _documentsRoot
      : Directory(
          p.join((await getApplicationSupportDirectory()).path, 'recent'));

  /// Folder of the entry [id], wherever it was saved.
  Future<Directory> _entryDir(String id) async {
    final current = Directory(p.join((await _root).path, id));
    if (current.existsSync()) return current;
    final oldRoot = await _oldRoot;
    if (oldRoot == null) return current;
    final old = Directory(p.join(oldRoot.path, id));
    return old.existsSync() ? old : current;
  }

  @override
  Future<EditProject> saveProject({
    String? pdfSourcePath,
    Uint8List? pdfBytes,
    required String pdfName,
    required int pageCount,
    required String annotationsJson,
    String? existingProjectId,
    String? savedPath,
  }) async {
    final id = existingProjectId ?? _uuid.v4();
    final dir = await _entryDir(id);
    final copy = File(p.join(dir.path, 'document.pdf'));

    String? sourcePath;
    if (!copy.existsSync()) {
      if (pdfBytes != null) {
        await dir.create(recursive: true);
        // Aside and rename: a half-written copy would pass for a good one.
        final tmp = File('${copy.path}.tmp');
        await tmp.writeAsBytes(pdfBytes, flush: true);
        await tmp.rename(copy.path);
      } else if (pdfSourcePath != null && _copiesPdf) {
        await dir.create(recursive: true);
        await _copyPdf(pdfSourcePath, copy);
      } else if (pdfSourcePath != null) {
        sourcePath = p.absolute(pdfSourcePath);
      } else {
        throw ArgumentError(
          'saveProject requires pdfBytes or pdfSourcePath for a new project.',
        );
      }
    }
    await dir.create(recursive: true);

    // Extract the annotations array from the AnnotationStore JSON string.
    final storeJson = jsonDecode(annotationsJson) as Map<String, dynamic>;
    final metadata = <String, dynamic>{
      'schema': 1,
      'id': id,
      'name': pdfName,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'pageCount': pageCount,
      'sourcePath': ?sourcePath,
      if (savedPath != null) 'saved': _stamp(savedPath),
      'annotations': storeJson['annotations'] as List<dynamic>,
    };

    final jsonFile = File(p.join(dir.path, 'project.json'));
    await _writeJson(jsonFile, metadata);
    return _parse(dir, jsonFile);
  }

  @override
  Future<List<EditProject>> listProjects() async {
    final roots = {(await _root).path, ?(await _oldRoot)?.path};
    final projects = <EditProject>[];
    for (final root in roots.map(Directory.new)) {
      if (!root.existsSync()) continue;
      await for (final entry in root.list()) {
        if (entry is! Directory) continue;
        final jsonFile = File(p.join(entry.path, 'project.json'));
        if (!jsonFile.existsSync()) continue;
        try {
          if (_copiesPdf) await _rescuePdf(entry, jsonFile);
          projects.add(_parse(entry, jsonFile));
        } catch (_) {
          // Damaged, or in a cloud folder that is not syncing: nothing the
          // user can act on from here. It comes back once it can be read.
        }
      }
    }
    projects.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return projects;
  }

  @override
  Future<EditProject?> loadProject(String id) async {
    final dir = await _entryDir(id);
    final jsonFile = File(p.join(dir.path, 'project.json'));
    if (!jsonFile.existsSync()) return null;
    return _parse(dir, jsonFile);
  }

  /// Removes the entry only; a PDF referenced by path is never touched.
  @override
  Future<void> deleteProject(String id) async {
    final dir = await _entryDir(id);
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  // ---------------------------------------------------------------------------

  /// Write aside and rename, so a crash mid-write cannot corrupt the project.
  static Future<void> _writeJson(File file, Map<String, dynamic> json) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(file.path);
  }

  /// Aside and rename: a half-written copy would pass for a good one.
  static Future<void> _copyPdf(String source, File target) async {
    final tmp = await File(source).copy('${target.path}.tmp');
    await tmp.rename(target.path);
  }

  /// v1.1.0 on Android only kept the path in the cache. While that file still
  /// exists, brings it here. If it cannot, the entry stays as it was.
  static Future<void> _rescuePdf(Directory dir, File jsonFile) async {
    try {
      final raw =
          jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      final source = raw['sourcePath'] as String?;
      if (source == null) return;
      final copy = File(p.join(dir.path, 'document.pdf'));
      if (!copy.existsSync()) {
        if (!File(source).existsSync()) return;
        await _copyPdf(source, copy);
      }
      await _writeJson(jsonFile, raw..remove('sourcePath'));
    } on FileSystemException {
      // No space left, for instance: tried again the next time.
    }
  }

  /// Identifies the exact file written, to notice later changes from outside.
  static Map<String, dynamic> _stamp(String path) {
    final stat = File(path).statSync();
    return {
      'path': p.absolute(path),
      'size': stat.size,
      'modified': stat.modified.millisecondsSinceEpoch,
    };
  }

  static String? _unchangedPath(Object? saved) {
    if (saved is! Map) return null;
    final path = saved['path'] as String;
    final now = _stamp(path);
    return now['size'] == saved['size'] && now['modified'] == saved['modified']
        ? path
        : null;
  }

  EditProject _parse(Directory dir, File jsonFile) {
    final raw = jsonDecode(jsonFile.readAsStringSync()) as Map<String, dynamic>;
    final sourcePath = raw['sourcePath'] as String?;
    final pdfPath = sourcePath ?? p.join(dir.path, 'document.pdf');
    return EditProject(
      id: raw['id'] as String,
      name: raw['name'] as String,
      savedAt: DateTime.parse(raw['savedAt'] as String),
      pageCount: raw['pageCount'] as int,
      pdfPath: pdfPath,
      projectJsonPath: jsonFile.path,
      ownsPdf: sourcePath == null,
      isAvailable: File(pdfPath).existsSync(),
      savedPath: _unchangedPath(raw['saved']),
    );
  }
}
