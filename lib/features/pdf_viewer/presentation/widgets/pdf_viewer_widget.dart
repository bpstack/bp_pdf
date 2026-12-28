import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../annotation/presentation/providers/annotation_providers.dart';
import '../../../annotation/presentation/widgets/annotation_layer.dart';
import '../providers/pdf_session_provider.dart';
import '../providers/viewer_controller_provider.dart';
import '../providers/viewer_state_providers.dart';

/// Wraps pdfrx's [PdfViewer] with Riverpod integration.
///
/// The widget owns the [PdfViewerController], publishes it via
/// [viewerControllerProvider] for sibling widgets (zoom controls, page
/// navigation, thumbnail rail), and mirrors the controller's current page
/// and zoom into [currentPageProvider] / [currentZoomProvider].
class PdfViewerWidget extends ConsumerStatefulWidget {
  const PdfViewerWidget({super.key});

  @override
  ConsumerState<PdfViewerWidget> createState() => _PdfViewerWidgetState();
}

class _PdfViewerWidgetState extends ConsumerState<PdfViewerWidget> {
  late final PdfViewerController _controller;
  late final ViewerControllerHolder _holder;
  PdfDocumentRefDirect? _documentRef;

  @override
  void initState() {
    super.initState();
    _controller = PdfViewerController();
    _controller.addListener(_onControllerChanged);
    _holder = ref.read(viewerControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _holder.set(_controller);
    });
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final page = _controller.pageNumber;
    if (page != null && page > 0) {
      ref.read(currentPageProvider.notifier).set(page);
    }
    final zoom = _controller.currentZoom;
    if (zoom > 0) {
      ref.read(currentZoomProvider.notifier).set(zoom);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    // `ref` is unusable here and providers cannot change while the tree is
    // being torn down, hence the captured notifier and the microtask.
    final holder = _holder;
    final controller = _controller;
    Future.microtask(() => holder.release(controller));
    super.dispose();
  }

  /// The same instance for as long as [document] is open. While pdfrx starts,
  /// PdfViewer gives up loading if a rebuild hands it another instance, even
  /// with an equal key, and the page stays blank.
  PdfDocumentRefDirect _refFor(PdfDocument document) {
    final current = _documentRef;
    if (current != null && identical(current.document, document)) return current;
    return _documentRef = PdfDocumentRefDirect(
      document,
      // PdfrxDataSource owns the document's lifecycle.
      autoDispose: false,
      // The default key is just the source name, so two files with the same
      // name (or a reopened one) would keep showing the previous document.
      key: PdfDocumentRefKey(document.sourceName, [identityHashCode(document)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final PdfDocument? document = ref.watch(pdfrxDataSourceProvider).document;
    if (document == null) {
      // Guard: ViewerScreen should not mount us without a document, but if
      // it does, render a placeholder rather than crash.
      return const SizedBox.shrink();
    }
    // The session may have been closed by the user; check via provider too.
    final hasSession = ref.watch(pdfSessionProvider) != null;
    if (!hasSession) return const SizedBox.shrink();

    return PdfViewer(
      _refFor(document),
      controller: _controller,
      params: PdfViewerParams(
        backgroundColor: Colors.transparent,
        // A second document can open at the very same position, which notifies
        // nothing: without this its zoom would stay unknown.
        onViewerReady: (_, _) => _onControllerChanged(),
        // Tap on empty space deselects; pdfrx still handles the tap itself.
        onGeneralTap: (context, controller, details) {
          if (details.type == PdfViewerGeneralTapType.tap) {
            ref.read(selectedAnnotationProvider.notifier).clear();
          }
          return false;
        },
        pageDropShadow: const BoxShadow(
          color: Colors.black26,
          blurRadius: 6,
          spreadRadius: 1,
          offset: Offset(1, 2),
        ),
        // pdfrx already wraps pageOverlaysBuilder output in a Positioned
        // at the page rect. Adding our own Positioned.fromRect(pageRect)
        // inside would double-offset the overlay, mis-placing taps and
        // the cursor region. Return AnnotationLayer directly — it fills
        // the pdfrx-provided Stack which is already sized to the page.
        pageOverlaysBuilder: (context, pageRect, page) => <Widget>[
          // The overlay sits above pdfrx's scroll surface and swallows wheel
          // events, so forward them (scroll and Ctrl+wheel zoom).
          Listener(
            onPointerSignal: _controller.handlePointerSignalEvent,
            child: AnnotationLayer(page: page),
          ),
        ],
      ),
    );
  }
}
