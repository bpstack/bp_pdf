import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../core/errors/user_message.dart';
import '../../../../core/result/result.dart';
import '../../../annotation/presentation/providers/annotation_providers.dart';
import '../../../annotation/presentation/widgets/properties_panel.dart';
import '../../../annotation/presentation/widgets/tool_panel.dart';
import '../../../export/presentation/providers/export_providers.dart';
import '../../../export/presentation/save_pdf.dart';
import '../../../project/presentation/providers/project_providers.dart';
import '../../../project/presentation/screens/projects_screen.dart';
import '../../../project/presentation/widgets/recent_documents.dart';
import '../../../project/presentation/widgets/unsaved_changes_dialog.dart';
import '../../domain/entities/pdf_failure.dart';
import '../../domain/entities/pdf_session.dart';
import '../providers/pdf_session_provider.dart';
import '../providers/viewer_controller_provider.dart';
import '../providers/viewer_state_providers.dart';
import '../widgets/page_navigation_bar.dart';
import '../widgets/pdf_viewer_widget.dart';
import '../widgets/thumbnail_rail.dart';
import '../widgets/zoom_controls.dart';

class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key});

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  bool _opening = false;
  bool _saving = false;
  bool _confirmingExit = false;
  late final AppLifecycleListener _lifecycle;

  /// Windows only (see `flutter_window.cpp`); a no-op elsewhere.
  static const _window = OptionalMethodChannel('bp_pdf/window');

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    HardwareKeyboard.instance.addHandler(_onKey);
    final launchFile = ref.read(launchFileProvider);
    if (launchFile != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _open(() => ref.read(pdfRepositoryProvider).openPdfFromPath(launchFile));
      });
    }
    _window.setMethodCallHandler((call) async {
      if (call.method == 'closeRequested' && await _confirmExit()) {
        await _window.invokeMethod<void>('close');
      }
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    _window.setMethodCallHandler(null);
    super.dispose();
  }

  /// Window close button on Linux; Windows goes through [_window].
  Future<AppExitResponse> _onExitRequested() async =>
      await _confirmExit() ? AppExitResponse.exit : AppExitResponse.cancel;

  Future<bool> _confirmExit() async {
    if (_confirmingExit) return false;
    _confirmingExit = true;
    try {
      return await confirmUnsavedChanges(context, ref);
    } finally {
      _confirmingExit = false;
    }
  }

  /// Applies a value still being typed (font size), as clicking a button would.
  void _commitTyping() {
    final focus = FocusManager.instance;
    if (focus.primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>() ==
        null) {
      return;
    }
    focus.primaryFocus!.unfocus();
    focus.applyFocusChangesIfNeeded();
  }

  /// Ctrl+O / Ctrl+S / Ctrl+Mayús+S / Ctrl+P / Ctrl+Z / Ctrl+Y (or
  /// Ctrl+Mayús+Z) / Supr / Esc.
  /// Handled globally because clicking an annotation gives focus to nothing, so focus-based shortcuts would not fire.
  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent || !mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyO) {
      _commitTyping();
      _openPdf();
      return true;
    }
    if (ref.read(pdfSessionProvider) == null) return false;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyS) {
      _commitTyping();
      final saveAs = HardwareKeyboard.instance.isShiftPressed;
      if (saveAs || ref.read(canSaveFileProvider)) _saveFile(saveAs: saveAs);
      return true;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyP) {
      _commitTyping();
      _print();
      return true;
    }
    // The shortcuts above open system dialogs. On Linux those get the key
    // release, so the next press arrives as a repeat and has to count.
    // Holding the key is harmless: each action ignores calls while it runs.
    if (event is! KeyDownEvent) return false;
    // Leave text fields (zoom, font size) their own editing keys.
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorStateOfType<EditableTextState>() != null) return false;

    final annotations = ref.read(annotationsProvider.notifier);
    if (ctrl) {
      if (event.logicalKey == LogicalKeyboardKey.keyZ) {
        HardwareKeyboard.instance.isShiftPressed
            ? annotations.redoAnnotations()
            : annotations.undoAnnotations();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyY) {
        annotations.redoAnnotations();
        return true;
      }
      return false;
    }
    final selectedId = ref.read(selectedAnnotationProvider);
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      // First leaves the tool, then the selection.
      if (ref.read(annotationToolProvider) != AnnotationTool.select) {
        ref.read(annotationToolProvider.notifier).reset();
        return true;
      }
      ref.read(selectedAnnotationProvider.notifier).clear();
      return selectedId != null;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete && selectedId != null) {
      annotations.removeLocal(selectedId);
      return true;
    }
    return false;
  }

  // Stable key for the PDF viewer so it survives the wide↔narrow layout switch.
  // Crossing the 700 dp breakpoint changes the body from a Row to a Column;
  // without a GlobalKey, Flutter rebuilds the subtree, recreating the viewer's
  // State (and pdfrx render surface) → the page would blank out. The GlobalKey
  // makes Flutter reparent the same element instead of destroying it.
  final GlobalKey _pdfViewerKey = GlobalKey();

  Future<void> _saveProject() async {
    // A second tap while saving would create a duplicate project.
    if (_saving) return;
    _saving = true;
    try {
      final project =
          await ref.read(projectsProvider.notifier).saveCurrentSession();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Guardado en Recientes: ${project.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error al guardar: ${userMessage(e)}')));
    } finally {
      _saving = false;
    }
  }

  void _openProjectsScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProjectsScreen()),
    );
  }

  Future<void> _saveFile({bool saveAs = false}) async {
    if (!await savePdf(context, ref, saveAs: saveAs) || !mounted) return;
    final path = ref.read(savedFileProvider)?.path;
    final inRecents = ref.read(exportProvider.notifier).addedToRecents;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          path == null
              ? 'PDF compartido.'
              : 'Guardado en $path'
                  '${inRecents ? '' : ', pero no se pudo añadir a Recientes.'}',
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _print() async {
    final finished = await ref.read(exportProvider.notifier).printDocument();
    if (!finished || !mounted) return;
    final result = ref.read(exportProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.hasError
            ? 'No se pudo imprimir. Comprueba la impresora e inténtalo de nuevo.'
            : 'Enviado a la impresora.'),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openPdf() => _open(ref.read(openPdfFromPickerProvider).call);

  Future<void> _open(Future<Result<PdfSession>> Function() opener) async {
    // An export in progress still reads the open document.
    if (_opening || ref.read(exportProvider).isLoading) return;
    setState(() => _opening = true);
    try {
      if (!await confirmUnsavedChanges(context, ref)) return;
      final result = await opener();
      if (!mounted) return;
      // A PDF saved from here opens with its annotations still editable.
      final path = result.valueOrNull?.sourcePath;
      if (path != null) {
        final project =
            await ref.read(projectsProvider.notifier).findBySavedPath(path);
        if (!mounted) return;
        if (project != null && await restoreDocument(context, ref, project)) {
          return;
        }
        if (!mounted) return;
      }
      result.when(
        success: (session) {
          // Reset annotation state for the new document.
          ref.read(annotationsProvider.notifier).clearAll();
          ref.read(selectedAnnotationProvider.notifier).clear();
          ref.read(annotationToolProvider.notifier).reset();
          ref.read(pdfSessionProvider.notifier).set(session);
          ref.read(currentPageProvider.notifier).set(1);
          ref.read(currentZoomProvider.notifier).set(0);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Abierto: ${session.sourceName} (${session.pageCount} pág.)'),
              duration: const Duration(seconds: 2),
            ),
          );
        },
        failure: (error) {
          if (error is PdfCancelledByUser) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al abrir PDF: $error')),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(hasUnsavedChangesProvider, (_, dirty) {
      _window.invokeMethod<void>('setConfirmClose', dirty);
    });
    final session = ref.watch(pdfSessionProvider);
    final hasDocument = session != null;
    final exportState = ref.watch(exportProvider);
    final isExporting = exportState.isLoading;
    final isWide = MediaQuery.sizeOf(context).width > 700;

    return PopScope(
      canPop: !ref.watch(hasUnsavedChangesProvider),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit()) await SystemNavigator.pop();
      },
      child: Scaffold(
      appBar: isWide
          ? _buildWideAppBar(context, session, isExporting)
          : _buildNarrowAppBar(context, session, isExporting),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth > 700;
          final contentRow = Row(
            children: [
              if (hasDocument && wide) const ThumbnailRail(),
              if (hasDocument && wide) const ToolPanel(),
              if (hasDocument && wide) const VerticalDivider(width: 1),
              Expanded(
                child: hasDocument
                    ? Stack(
                        children: [
                          Positioned.fill(
                            child: PdfViewerWidget(key: _pdfViewerKey),
                          ),
                          // Floats over the viewer: if it took its own space,
                          // selecting would resize the viewer and move the page
                          // under the cursor (breaking drag and double click).
                          if (wide)
                            const Positioned(
                              top: 12,
                              right: 16,
                              bottom: 12,
                              // Scrolls when a phone in landscape is too short.
                              child: Align(
                                alignment: Alignment.topRight,
                                child: Material(
                                  elevation: 4,
                                  clipBehavior: Clip.antiAlias,
                                  borderRadius:
                                      BorderRadius.all(Radius.circular(12)),
                                  child: SingleChildScrollView(
                                    child: PropertiesPanel(),
                                  ),
                                ),
                              ),
                            ),
                          if (isExporting)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: LinearProgressIndicator(
                                value: exportState.progress?.toDouble(),
                                semanticsLabel: 'Generando el PDF',
                              ),
                            ),
                        ],
                      )
                    : _EmptyState(
                        onOpen: _openPdf,
                        onOpenProjects: _openProjectsScreen,
                        busy: _opening,
                      ),
              ),
            ],
          );

          if (!wide && hasDocument) {
            return Column(
              children: [
                ToolPanel(horizontal: true),
                Expanded(child: contentRow),
              ],
            );
          }
          return contentRow;
        },
      ),
      // As a Scaffold slot, the floating button is placed above it.
      bottomNavigationBar: hasDocument && !isWide
          ? _NarrowBottomBar(totalPages: session.pageCount)
          : null,
      floatingActionButton: hasDocument && !isWide
          ? _PropertiesFab(isVisible: true)
          : null,
      ),
    );
  }

  static const _spinner = SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

  /// Name of the file being saved to (or the opened one), with a dot while there are unsaved changes.
  Widget _buildTitle(PdfSession? session) {
    final dirty = ref.watch(hasUnsavedChangesProvider);
    final savedPath = ref.watch(savedFileProvider)?.path;
    final name = savedPath == null ? session?.sourceName : p.basename(savedPath);
    return Text(
      session == null ? 'BP PDF' : '${dirty ? '• ' : ''}$name',
      overflow: TextOverflow.ellipsis,
    );
  }

  PreferredSizeWidget _buildWideAppBar(
    BuildContext context,
    PdfSession? session,
    bool isExporting,
  ) {
    // Below this width labelled buttons would squeeze the title out.
    final compact = MediaQuery.sizeOf(context).width < 1000;
    final canSave = ref.watch(canSaveFileProvider) && !isExporting;

    Widget action({
      required String label,
      required String tooltip,
      required Widget icon,
      required VoidCallback? onPressed,
      bool primary = false,
    }) {
      if (compact) {
        return IconButton(tooltip: tooltip, icon: icon, onPressed: onPressed);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Tooltip(
          message: tooltip,
          child: primary
              ? FilledButton.icon(
                  onPressed: onPressed, icon: icon, label: Text(label))
              : FilledButton.tonalIcon(
                  onPressed: onPressed, icon: icon, label: Text(label)),
        ),
      );
    }

    return AppBar(
      title: _buildTitle(session),
      actions: [
        if (session != null) ...[
          PageNavigationBar(totalPages: session.pageCount),
          const SizedBox(width: 8),
          const ZoomControls(),
          const SizedBox(width: 8),
        ],
        action(
          label: 'Abrir PDF',
          tooltip: 'Abrir PDF (Ctrl+O)',
          icon: _opening ? _spinner : const Icon(Icons.folder_open),
          onPressed: _opening || isExporting ? null : _openPdf,
        ),
        if (session != null) ...[
          if (isMobilePlatform)
            action(
              label: 'Compartir',
              tooltip: 'Compartir PDF',
              icon: isExporting ? _spinner : const Icon(Icons.share_outlined),
              onPressed: isExporting ? null : _saveFile,
              primary: true,
            )
          else
            action(
              label: 'Guardar',
              tooltip: 'Guardar (Ctrl+S)',
              icon: isExporting ? _spinner : const Icon(Icons.save_outlined),
              onPressed: canSave ? _saveFile : null,
              primary: true,
            ),
          _buildMenu(session, isExporting),
        ],
        const SizedBox(width: 4),
      ],
    );
  }

  PreferredSizeWidget _buildNarrowAppBar(
    BuildContext context,
    PdfSession? session,
    bool isExporting,
  ) {
    final canSave = ref.watch(canSaveFileProvider) && !isExporting;
    return AppBar(
      title: _buildTitle(session),
      actions: [
        IconButton(
          tooltip: 'Abrir PDF',
          icon: _opening ? _spinner : const Icon(Icons.folder_open),
          onPressed: _opening || isExporting ? null : _openPdf,
        ),
        if (session != null) ...[
          if (isMobilePlatform)
            IconButton(
              tooltip: 'Compartir PDF',
              icon: isExporting ? _spinner : const Icon(Icons.share_outlined),
              onPressed: isExporting ? null : _saveFile,
            )
          else
            IconButton(
              tooltip: 'Guardar (Ctrl+S)',
              icon: isExporting ? _spinner : const Icon(Icons.save_outlined),
              onPressed: canSave ? _saveFile : null,
            ),
          _buildMenu(session, isExporting),
        ],
      ],
    );
  }

  /// Secondary actions, shared by both layouts.
  Widget _buildMenu(PdfSession session, bool isExporting) {
    PopupMenuItem<VoidCallback> item(
            IconData icon, String label, VoidCallback onTap) =>
        PopupMenuItem(
          value: onTap,
          child: ListTile(
            leading: Icon(icon),
            title: Text(label),
            contentPadding: EdgeInsets.zero,
          ),
        );

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Más opciones',
      enabled: !isExporting,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (!isMobilePlatform)
          item(Icons.save_as_outlined, 'Guardar como…',
              () => _saveFile(saveAs: true)),
        item(Icons.print_outlined, 'Imprimir…', _print),
        // Desktop's "Guardar" already does this.
        if (isMobilePlatform)
          item(Icons.save_outlined, 'Guardar en Recientes', _saveProject),
        item(Icons.history, 'Recientes', _openProjectsScreen),
      ],
    );
  }
}

/// Bottom bar for the narrow (mobile) layout: page navigation + zoom controls.
/// Lives at the bottom so the app bar stays uncluttered and the save/export
/// menu is never pushed off-screen. Zoom drives pdfrx's real scale via the
/// shared controller, so it works with or without touch (and complements
/// pinch-to-zoom). Horizontally scrollable to survive very narrow screens.
class _NarrowBottomBar extends ConsumerWidget {
  const _NarrowBottomBar({required this.totalPages});

  final int totalPages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(viewerControllerProvider);
    final zoom = ref.watch(currentZoomProvider);
    final page = ref.watch(currentPageProvider);
    final ready = controller != null && zoom > 0;
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 48,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PageNavigationBar(totalPages: totalPages),
                const VerticalDivider(width: 1, indent: 8, endIndent: 8),
                IconButton(
                  tooltip: 'Reducir',
                  icon: const Icon(Icons.zoom_out),
                  onPressed: !ready
                      ? null
                      : () => ZoomControls.zoomTo(
                          controller, controller.currentZoom / ZoomControls.step),
                ),
                IconButton(
                  tooltip: 'Aumentar',
                  icon: const Icon(Icons.zoom_in),
                  onPressed: !ready
                      ? null
                      : () => ZoomControls.zoomTo(
                          controller, controller.currentZoom * ZoomControls.step),
                ),
                IconButton(
                  tooltip: 'Ajustar a la página',
                  icon: const Icon(Icons.fit_screen),
                  onPressed: !ready
                      ? null
                      : () => controller.goTo(
                          controller.calcMatrixForFit(
                              pageNumber: page < 1 ? 1 : page),
                          duration: Duration.zero,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FAB shown on narrow screens (≤ 700 dp) that opens [PropertiesPanel]
/// as a modal bottom sheet.
class _PropertiesFab extends ConsumerWidget {
  const _PropertiesFab({required this.isVisible});
  final bool isVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isVisible) return const SizedBox.shrink();
    final tool = ref.watch(annotationToolProvider);
    final selectedId = ref.watch(selectedAnnotationProvider);
    // Only show FAB when there are properties to display.
    final hasProps = switch (tool) {
      AnnotationTool.select => selectedId != null,
      AnnotationTool.addImage => false,
      _ => true,
    };
    if (!hasProps) return const SizedBox.shrink();
    return FloatingActionButton.small(
      tooltip: 'Propiedades',
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        // Only as tall as its content and without dimming the page, so changes
        // are seen as they are made.
        barrierColor: Colors.transparent,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding:
                EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: const SingleChildScrollView(
              child: PropertiesPanel(fillWidth: true),
            ),
          ),
        ),
      ),
      child: const Icon(Icons.tune),
    );
  }
}

/// Start screen: open a PDF or carry on with a recent one.
class _EmptyState extends ConsumerWidget {
  const _EmptyState({
    required this.onOpen,
    required this.onOpenProjects,
    required this.busy,
  });

  static const _maxRecents = 5;

  final VoidCallback onOpen;
  final VoidCallback onOpenProjects;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final recents = ref.watch(projectsProvider).value ?? const [];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (recents.isEmpty) ...[
                Icon(Icons.picture_as_pdf, size: 96, color: scheme.outline),
                const SizedBox(height: 12),
                Text('Abre un PDF para empezar', style: text.titleMedium),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                onPressed: busy ? null : onOpen,
                icon: const Icon(Icons.folder_open),
                label: const Text('Abrir PDF'),
              ),
              if (recents.isNotEmpty) ...[
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(child: Text('Recientes', style: text.titleMedium)),
                    TextButton(
                      onPressed: busy ? null : onOpenProjects,
                      child: const Text('Ver todos'),
                    ),
                  ],
                ),
                for (final project in recents.take(_maxRecents))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: RecentDocumentTile(
                      project: project,
                      onTap: () => openRecentDocument(context, ref, project),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
