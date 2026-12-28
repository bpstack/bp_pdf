import '../entities/annotation.dart';

/// In-memory annotation store contract.
///
/// Implemented in `data/` and reached through Riverpod providers.
abstract class AnnotationStore {
  /// All annotations currently held, regardless of page.
  List<Annotation> listAll();

  /// Look up a single annotation by its UUID.
  Annotation? getById(String id);

  /// Append a new annotation. If [annotation.id] already exists the call
  /// is a no-op (returns `false`); on insert it returns `true`.
  bool add(Annotation annotation);

  /// Replace an existing annotation by id. Returns `false` if the id is
  /// unknown. Replacing it with an equal one is not an undo step.
  bool update(Annotation annotation);

  /// Remove an annotation by id. Returns `true` if something was removed.
  bool remove(String id);

  /// Drop every annotation and reset the undo/redo stacks.
  /// Called when a new document is opened — not undoable.
  void clear();

  /// Undo the last undoable mutation. Returns `true` if something was undone.
  bool undo();

  /// Redo the last undone mutation. Returns `true` if something was redone.
  bool redo();

  /// Whether [undo] has something to revert.
  bool get canUndo;

  /// Whether [redo] has something to replay.
  bool get canRedo;

  /// Serialize the entire store to a JSON document.
  String toJson();

  /// Restore the store contents from a JSON document produced by [toJson].
  /// Throws [FormatException] on invalid input.
  void loadFromJson(String source);
}
