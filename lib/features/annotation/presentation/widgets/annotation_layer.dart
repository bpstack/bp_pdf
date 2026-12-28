import 'dart:convert' show base64Decode;
import 'dart:math' show min, max;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../services/font_registry/annotation_text_style.dart';
import '../../../../services/image_loader/remove_background.dart';
import '../../domain/entities/annotation.dart';
import '../../domain/entities/page_rect.dart';
import '../../domain/entities/pdf_point.dart';
import '../painters/stroke_painter.dart';
import '../providers/annotation_providers.dart';

bool get isTouchPlatform =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Per-page overlay widget. Returned by [PdfViewerParams.pageOverlaysBuilder]
/// for every visible page; renders all annotations of that page on top of
/// pdfrx's own rendering.
///
/// Text content is entered through a modal dialog (not inline) — editing inside
/// pdfrx's overlay fought pdfrx for keyboard focus, so a dialog (its own focus
/// scope) is reliable. Coordinates are always in PDF points (R5); a single
/// scale factor maps points to overlay pixels.
class AnnotationLayer extends ConsumerStatefulWidget {
  const AnnotationLayer({super.key, required this.page});
  final PdfPage page;

  @override
  ConsumerState<AnnotationLayer> createState() => _AnnotationLayerState();
}

class _AnnotationLayerState extends ConsumerState<AnnotationLayer> {
  PdfPage get page => widget.page;

  // Active resize state — updated on every pointer move, committed on pan end.
  String? _resizingId;
  double _resizeDx = 0;
  double _resizeDy = 0;
  // Pre-resize base (PDF points) captured on pan-start — avoids double-counting delta.
  double _resizeBaseW = 0;
  double _resizeBaseH = 0;

  // Active move (drag) state — lifted here (not local to the annotation widget)
  // so the resize handle, which is a sibling Positioned, follows the annotation
  // live during a drag instead of snapping to the new corner only on release.
  String? _movingId;
  double _moveDx = 0;
  double _moveDy = 0;

  // One GlobalKey per annotation: lets us read the actual rendered size
  // (from the previous frame) to position the resize handle correctly even
  // when the annotation is auto-sized (e.g. text with rect.width == 0).
  final Map<String, GlobalKey> _keys = {};

  // Box being drawn with the cover / highlight tools, in overlay pixels.
  Offset? _boxStart;
  Offset? _boxEnd;

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  /// Rendered pixel size of annotation [id] from the previous frame, or null
  /// if the widget hasn't been laid out yet (first frame).
  Size? _renderedSize(String id) {
    final rb = _keys[id]?.currentContext?.findRenderObject() as RenderBox?;
    return rb?.hasSize == true ? rb!.size : null;
  }

  void _onResizeStart(String id, double scale) {
    final a = ref.read(annotationsProvider).where((a) => a.id == id).firstOrNull;
    if (a == null) return;
    final rendered = _renderedSize(id);
    // Capture the base dimensions BEFORE any delta is applied.
    final baseW = a.rect.width > 0
        ? a.rect.width
        : (rendered != null ? rendered.width / scale : 80.0);
    final baseH = a.rect.height > 0
        ? a.rect.height
        : (rendered != null ? rendered.height / scale : 20.0);
    setState(() {
      _resizingId = id;
      _resizeDx = 0;
      _resizeDy = 0;
      _resizeBaseW = baseW;
      _resizeBaseH = baseH;
    });
  }

  void _onResizeUpdate(String id, double dx, double dy) {
    setState(() { _resizeDx += dx; _resizeDy += dy; });
  }

  void _onMoveStart(String id) {
    ref.read(selectedAnnotationProvider.notifier).set(id);
    setState(() { _movingId = id; _moveDx = 0; _moveDy = 0; });
  }

  void _onMoveUpdate(double dx, double dy) {
    setState(() { _moveDx += dx; _moveDy += dy; });
  }

  void _onMoveEnd(String id, double scale) {
    final a = ref.read(annotationsProvider).where((a) => a.id == id).firstOrNull;
    if (a != null && (_moveDx != 0 || _moveDy != 0)) {
      // Keep it on the page: outside, it could no longer be grabbed and would
      // be missing from the export.
      final rendered = _renderedSize(id);
      final w = a.rect.width > 0 ? a.rect.width : (rendered?.width ?? 0) / scale;
      final h = a.rect.height > 0 ? a.rect.height : (rendered?.height ?? 0) / scale;
      ref.read(annotationsProvider.notifier).moveLocal(
            id,
            a.rect.copyWith(
              x: (a.rect.x + _moveDx / scale).clamp(0.0, max(0.0, page.width - w)),
              y: (a.rect.y + _moveDy / scale).clamp(0.0, max(0.0, page.height - h)),
            ),
          );
    }
    setState(() { _movingId = null; _moveDx = 0; _moveDy = 0; });
  }

  /// Size of [a], in PDF points, with the ongoing resize applied. It stops at
  /// the edge of the page: past it, the handle could no longer be grabbed and
  /// that part would be missing from the saved PDF.
  Size _resizedSize(Annotation a, double scale) {
    if (a is ImageAnnotation) {
      // Keeps the proportions: follows the pointer along the diagonal.
      final w = _resizeBaseW, h = _resizeBaseH;
      final smallest = 10 / max(w, h);
      final largest =
          min((page.width - a.rect.x) / w, (page.height - a.rect.y) / h);
      final factor =
          (1 + (_resizeDx * w + _resizeDy * h) / scale / (w * w + h * h))
              .clamp(smallest, max(smallest, largest));
      return Size(w * factor, h * factor);
    }
    final (minW, minH) = a is TextAnnotation ? (20.0, 10.0) : (3.0, 3.0);
    return Size(
      (_resizeBaseW + _resizeDx / scale)
          .clamp(minW, max(minW, page.width - a.rect.x)),
      (_resizeBaseH + _resizeDy / scale)
          .clamp(minH, max(minH, page.height - a.rect.y)),
    );
  }

  void _onResizeEnd(String id, double scale) {
    final a = ref.read(annotationsProvider).where((a) => a.id == id).firstOrNull;
    if (a != null) {
      // Text resizes both dims like rect: once resized it becomes a fixed box.
      final size = _resizedSize(a, scale);
      ref.read(annotationsProvider.notifier).moveLocal(
            id, a.rect.copyWith(width: size.width, height: size.height));
    }
    setState(() { _resizingId = null; _resizeDx = 0; _resizeDy = 0; });
  }

  @override
  Widget build(BuildContext context) {
    final tool = ref.watch(annotationToolProvider);
    final annotations = ref.watch(annotationsForPageProvider(page.pageNumber));
    final selectedId = ref.watch(selectedAnnotationProvider);
    final pageWidth = page.width;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double scale =
            constraints.maxWidth <= 0 ? 1.0 : constraints.maxWidth / pageWidth;

        final cursor = switch (tool) {
          AnnotationTool.addText => SystemMouseCursors.text,
          AnnotationTool.addStroke ||
          AnnotationTool.addImage =>
            SystemMouseCursors.precise,
          AnnotationTool.addRect ||
          AnnotationTool.addHighlight =>
            SystemMouseCursors.cell,
          _ => MouseCursor.defer,
        };

        // Text and pictures have no box to draw: only a position.
        final drawsBox = tool == AnnotationTool.addRect ||
            tool == AnnotationTool.addHighlight;

        // pdfrx composes page overlays as siblings ON TOP of its scroll surface,
        // and a Stack hit-test stops at the first hit child. With the select
        // tool only the annotations themselves are hittable, so dragging or
        // pinching anywhere else reaches pdfrx natively. The add tools do cover
        // the whole page.
        return MouseRegion(
          hitTestBehavior: HitTestBehavior.deferToChild,
          cursor: cursor,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              // Tap layer that places new annotations.
              if (drawsBox ||
                  tool == AnnotationTool.addText ||
                  tool == AnnotationTool.addImage)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) =>
                        _onBackgroundTap(context, details.localPosition, scale),
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: drawsBox
                        ? (d) => setState(() {
                              _boxStart = d.localPosition;
                              _boxEnd = d.localPosition;
                            })
                        : null,
                    onPanUpdate: drawsBox
                        ? (d) => setState(() => _boxEnd = d.localPosition)
                        : null,
                    onPanEnd: drawsBox ? (_) => _commitBox(scale) : null,
                    onPanCancel: _clearBox,
                    child: const SizedBox.expand(),
                  ),
                ),
              if (_boxStart != null && _boxEnd != null) _buildBoxPreview(tool),

              // Existing annotations + resize handles (separate Positioned so
              // they never compete with the move GestureDetector).
              for (final a in annotations) ...[
                _buildPositioned(a, scale, selectedId),
                if (a.id == selectedId &&
                    tool == AnnotationTool.select &&
                    a is! StrokeAnnotation)
                  _buildResizeHandle(a, scale),
              ],

              // Live stroke drawing layer
              if (tool == AnnotationTool.addStroke)
                Positioned.fill(
                  child: _StrokeDrawingLayer(page: page, scale: scale),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Resize handle as a standalone [Positioned] in the outer Stack.
  /// Keeping it outside [_AnnotationWidget] means it never competes with
  /// the move [GestureDetector] in the gesture arena.
  Widget _buildResizeHandle(Annotation a, double scale) {
    final isResizing = _resizingId == a.id;

    // Prefer the actual rendered pixel size (GlobalKey) so the handle lands
    // exactly at the corner even for auto-sized text (rect.width == 0).
    final rendered = _renderedSize(a.id);

    double effWpx; // effective width in screen pixels
    double effHpx; // effective height in screen pixels

    if (isResizing) {
      final size = _resizedSize(a, scale);
      effWpx = size.width * scale;
      effHpx = size.height * scale;
    } else {
      // Prefer explicit rect dims; fall back to rendered size only for an
      // auto-sized text box that has not been resized yet (width/height == 0).
      effWpx = a.rect.width > 0 ? a.rect.width * scale : (rendered?.width ?? 80.0);
      effHpx = a.rect.height > 0 ? a.rect.height * scale : (rendered?.height ?? 20.0);
    }

    // Follow the annotation live while it is being dragged.
    final moveOffX = _movingId == a.id ? _moveDx : 0.0;
    final moveOffY = _movingId == a.id ? _moveDy : 0.0;

    // Centre the handle on the bottom-right corner. The visible square is small
    // but its touch area is finger-sized on mobile.
    final touch = isTouchPlatform ? 40.0 : 20.0;
    final left = a.rect.x * scale + moveOffX + effWpx - touch / 2;
    final top = a.rect.y * scale + moveOffY + effHpx - touch / 2;

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => _onResizeStart(a.id, scale),
        onPanUpdate: (d) => _onResizeUpdate(a.id, d.delta.dx, d.delta.dy),
        onPanEnd: (_) => _onResizeEnd(a.id, scale),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeDownRight,
          child: SizedBox.square(
            dimension: touch,
            child: Center(
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: Colors.indigoAccent,
                  border: Border.all(color: Colors.white, width: 1.5),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds a [Positioned] for [a], expanding its dimensions live during resize.
  Widget _buildPositioned(Annotation a, double scale, String? selectedId) {
    final double? displayW;
    final double? displayH;

    if (_resizingId == a.id) {
      final size = _resizedSize(a, scale);
      displayW = size.width;
      displayH = size.height;
    } else if (a is TextAnnotation) {
      // Auto-size (null) until the user resizes; afterwards it is a fixed box
      // with explicit width AND height, exactly like a rect.
      displayW = a.rect.width > 0 ? a.rect.width : null;
      displayH = a.rect.height > 0 ? a.rect.height : null;
    } else {
      displayW = a.rect.width;
      displayH = a.rect.height;
    }

    final moveOffX = _movingId == a.id ? _moveDx : 0.0;
    final moveOffY = _movingId == a.id ? _moveDy : 0.0;

    return Positioned(
      left: a.rect.x * scale + moveOffX,
      top: a.rect.y * scale + moveOffY,
      width: displayW != null ? displayW * scale : null,
      height: displayH != null ? displayH * scale : null,
      child: _AnnotationWidget(
        key: _keyFor(a.id),
        annotation: a,
        scale: scale,
        isSelected: a.id == selectedId,
        autoSizeText: a is TextAnnotation && displayW == null,
        maxTextWidth: scale *
            textMaxWidth(boxWidth: 0, x: a.rect.x, pageWidth: page.width),
        onMoveStart: _onMoveStart,
        onMoveUpdate: _onMoveUpdate,
        onMoveEnd: _onMoveEnd,
      ),
    );
  }

  void _clearBox() {
    if (_boxStart == null) return;
    setState(() { _boxStart = null; _boxEnd = null; });
  }

  Widget _buildBoxPreview(AnnotationTool tool) {
    final (argb, opacity) = _boxStyle(tool);
    return Positioned.fromRect(
      rect: Rect.fromPoints(_boxStart!, _boxEnd!),
      child: IgnorePointer(
        child: _RectAnnotationVisual(
          colorArgb: argb,
          opacity: opacity,
          isSelected: true,
        ),
      ),
    );
  }

  (int, double) _boxStyle(AnnotationTool tool) {
    if (tool == AnnotationTool.addHighlight) {
      final s = ref.read(highlightStyleProvider);
      return (s.colorArgb, s.opacity);
    }
    final s = ref.read(rectStyleProvider);
    return (s.colorArgb, s.opacity);
  }

  void _commitBox(double scale) {
    final start = _boxStart;
    final end = _boxEnd;
    _clearBox();
    if (start == null || end == null) return;
    // The pointer can leave the page mid-drag.
    final box = Rect.fromPoints(start / scale, end / scale)
        .intersect(Offset.zero & Size(page.width, page.height));
    if (box.width < 3 || box.height < 3) return;
    _addBox(PageRect(
        x: box.left, y: box.top, width: box.width, height: box.height));
  }

  /// Adds a cover or highlight box, depending on the active tool, and selects it.
  void _addBox(PageRect rect) {
    final tool = ref.read(annotationToolProvider);
    final (argb, opacity) = _boxStyle(tool);
    final id = 'a-${DateTime.now().microsecondsSinceEpoch}';
    ref.read(annotationsProvider.notifier).addLocal(
          tool == AnnotationTool.addHighlight
              ? Annotation.highlight(
                  id: id,
                  pageNumber: page.pageNumber,
                  rect: rect,
                  colorArgb: argb,
                  opacity: opacity,
                )
              : Annotation.rect(
                  id: id,
                  pageNumber: page.pageNumber,
                  rect: rect,
                  colorArgb: argb,
                  opacity: opacity,
                ),
        );
    ref.read(annotationToolProvider.notifier).set(AnnotationTool.select);
    ref.read(selectedAnnotationProvider.notifier).set(id);
  }

  /// Places the chosen picture centred on ([x], [y]), in PDF points: a third of
  /// the page wide, at most half of it tall, and always inside.
  void _placeImage(double x, double y) {
    final image = ref.read(pendingImageProvider);
    ref.read(annotationToolProvider.notifier).set(AnnotationTool.select);
    if (image == null) return;
    ref.read(pendingImageProvider.notifier).set(null);

    final factor =
        min(page.width / 3 / image.width, page.height / 2 / image.height);
    final w = image.width * factor;
    final h = image.height * factor;
    final id = 'a-${DateTime.now().microsecondsSinceEpoch}';
    ref.read(annotationsProvider.notifier).addLocal(Annotation.image(
          id: id,
          pageNumber: page.pageNumber,
          rect: PageRect(
            x: (x - w / 2).clamp(0.0, page.width - w),
            y: (y - h / 2).clamp(0.0, page.height - h),
            width: w,
            height: h,
          ),
          pngBase64: image.pngBase64,
        ));
    ref.read(selectedAnnotationProvider.notifier).set(id);
  }

  Future<void> _onBackgroundTap(
    BuildContext context,
    Offset localPosition,
    double scale,
  ) async {
    final tool = ref.read(annotationToolProvider);
    final double xPoints = localPosition.dx / scale;
    final double yPoints = localPosition.dy / scale;
    // Pages can be smaller than the default box.
    final double defaultRectW = min(150, page.width);
    final double defaultRectH = min(40, page.height);
    final double clampedRectX = xPoints.clamp(0, page.width - defaultRectW);
    final double clampedRectY = yPoints.clamp(0, page.height - defaultRectH);

    if (tool == AnnotationTool.addImage) {
      _placeImage(xPoints, yPoints);
    } else if (tool == AnnotationTool.addText) {
      final id = 'a-${DateTime.now().microsecondsSinceEpoch}';
      final text = await showAnnotationTextDialog(context, initialText: '');
      if (!mounted) return;
      ref.read(annotationToolProvider.notifier).set(AnnotationTool.select);
      if (text == null || text.trim().isEmpty) return;
      final style = ref.read(textStyleProvider);
      final position = _placeText(text.trim(), style, xPoints, yPoints);
      ref.read(annotationsProvider.notifier).addLocal(Annotation.text(
            id: id,
            pageNumber: page.pageNumber,
            rect: PageRect(
                x: position.dx, y: position.dy, width: 0, height: 0),
            text: text.trim(),
            fontFamily: style.fontFamily,
            fontSize: style.fontSize,
            colorArgb: style.colorArgb,
          ));
      ref.read(selectedAnnotationProvider.notifier).set(id);
    } else {
      _addBox(PageRect(
          x: clampedRectX, y: clampedRectY, width: defaultRectW, height: defaultRectH));
    }
  }

  /// Where to put a new [text] tapped at ([x], [y]), in PDF points: right there,
  /// or as far back as it takes to fit in the page. A long one wraps instead of
  /// moving further than needed for a readable column.
  Offset _placeText(String text, TextStyleSpec style, double x, double y) {
    const minColumn = 120.0;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: annotationTextStyle(
          fontFamily: style.fontFamily,
          fontSize: style.fontSize,
          colorArgb: style.colorArgb,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = min(painter.width + 2 * kTextPaddingX, minColumn);
    final double left = x.clamp(0.0, max(0.0, page.width - width));
    painter.layout(
      maxWidth: max(
        0.0,
        textMaxWidth(boxWidth: 0, x: left, pageWidth: page.width) -
            2 * kTextPaddingX,
      ),
    );
    final height = painter.height + 2 * kTextPaddingY;
    painter.dispose();
    return Offset(left, y.clamp(0.0, max(0.0, page.height - height)));
  }
}

/// Modal dialog to enter/edit annotation text. Returns the text, or `null` if
/// cancelled. Lives outside pdfrx's focus scope, so typing (incl. Space) works.
Future<String?> showAnnotationTextDialog(
  BuildContext context, {
  required String initialText,
}) {
  return showDialog<String>(
    context: context,
    useRootNavigator: true,
    // A stray click outside must not throw away what was typed.
    barrierDismissible: false,
    builder: (_) => _TextInputDialog(initialText: initialText),
  );
}

/// Lets the user rewrite [a]; leaving it empty removes it.
Future<void> editTextAnnotation(
    BuildContext context, WidgetRef ref, TextAnnotation a) async {
  final annotations = ref.read(annotationsProvider.notifier);
  final text = await showAnnotationTextDialog(context, initialText: a.text);
  if (text == null || text.trim() == a.text) return;
  if (text.trim().isEmpty) {
    annotations.removeLocal(a.id);
  } else {
    annotations.updateLocal(a.copyWith(text: text.trim()));
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({required this.initialText});
  final String initialText;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _accept() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Texto'),
      content: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, control: true):
              _accept,
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).pop(),
        },
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLines: null,
          decoration: InputDecoration(
            hintText: 'Escribe el texto',
            helperText: isTouchPlatform ? null : 'Ctrl+Intro para aceptar',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _accept,
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Live stroke drawing
// ---------------------------------------------------------------------------

/// Captures pan gestures and draws the stroke in progress using [InProgressStrokePainter].
/// On pan end, converts screen points to PDF points and commits a [StrokeAnnotation].
/// Stays in [AnnotationTool.addStroke] mode after each stroke so multiple
/// strokes can be drawn without re-selecting the tool.
class _StrokeDrawingLayer extends ConsumerStatefulWidget {
  const _StrokeDrawingLayer({required this.page, required this.scale});

  final PdfPage page;
  final double scale;

  @override
  ConsumerState<_StrokeDrawingLayer> createState() => _StrokeDrawingLayerState();
}

class _StrokeDrawingLayerState extends ConsumerState<_StrokeDrawingLayer> {
  final List<Offset> _screenPoints = [];

  @override
  Widget build(BuildContext context) {
    final strokeStyle = ref.watch(strokeStyleProvider);
    final strokeWidthPx = strokeStyle.strokeWidth * widget.scale;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Start the ink where the pointer went down, not after the drag slop.
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (d) => setState(() {
        _screenPoints
          ..clear()
          ..add(d.localPosition);
      }),
      onPanUpdate: (d) => setState(() => _screenPoints.add(d.localPosition)),
      onPanEnd: (_) => _commitStroke(),
      // A tap leaves a dot, as a pen would: the one on an "i", a full stop.
      onTapUp: (d) {
        _screenPoints
          ..clear()
          ..add(d.localPosition);
        _commitStroke();
      },
      child: CustomPaint(
        painter: InProgressStrokePainter(
          points: List<Offset>.from(_screenPoints),
          colorArgb: strokeStyle.colorArgb,
          strokeWidthPx: strokeWidthPx,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }

  void _commitStroke() {
    if (_screenPoints.isEmpty) return;
    // Round caps turn a tiny segment into a dot, on screen and in the PDF.
    if (_screenPoints.length == 1) {
      _screenPoints.add(_screenPoints.first + const Offset(0.01, 0));
    }

    final scale = widget.scale;
    final page = widget.page;

    // Convert screen pixels → PDF points (page-absolute)
    final pdfPoints = _screenPoints
        // The pointer can leave the page mid-stroke.
        .map((p) => PagePoint(
              x: (p.dx / scale).clamp(0.0, page.width),
              y: (p.dy / scale).clamp(0.0, page.height),
            ))
        .toList(growable: false);

    // Bounding box with a small padding equal to half stroke width
    double minX = double.infinity, minY = double.infinity;
    double maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final p in pdfPoints) {
      minX = min(minX, p.x);
      minY = min(minY, p.y);
      maxX = max(maxX, p.x);
      maxY = max(maxY, p.y);
    }

    final strokeStyle = ref.read(strokeStyleProvider);
    final pad = strokeStyle.strokeWidth / 2;
    final boxX = max(0.0, minX - pad);
    final boxY = max(0.0, minY - pad);
    final boxW = max(1.0, min(page.width, maxX + pad) - boxX);
    final boxH = max(1.0, min(page.height, maxY + pad) - boxY);

    final id = 'a-${DateTime.now().microsecondsSinceEpoch}';
    ref.read(annotationsProvider.notifier).addLocal(Annotation.stroke(
          id: id,
          pageNumber: page.pageNumber,
          points: pdfPoints,
          rect: PageRect(x: boxX, y: boxY, width: boxW, height: boxH),
          colorArgb: strokeStyle.colorArgb,
          strokeWidth: strokeStyle.strokeWidth,
        ));

    setState(() => _screenPoints.clear());
  }
}

// ---------------------------------------------------------------------------
// Per-annotation widget
// ---------------------------------------------------------------------------

/// A single annotation, positioned and interactive.
///
/// Dragging is reported to the parent ([_AnnotationLayerState]) via callbacks;
/// the parent holds the live drag offset and applies it to both this widget's
/// [Positioned] and the sibling resize handle, so they move together.
class _AnnotationWidget extends ConsumerWidget {
  const _AnnotationWidget({
    super.key,
    required this.annotation,
    required this.scale,
    required this.isSelected,
    required this.autoSizeText,
    required this.maxTextWidth,
    required this.onMoveStart,
    required this.onMoveUpdate,
    required this.onMoveEnd,
  });

  final Annotation annotation;
  final double scale;
  final bool isSelected;
  /// True when this TextAnnotation has no explicit width and should auto-size.
  final bool autoSizeText;
  /// Room, in pixels, between an auto-sized text and the edge of the page.
  final double maxTextWidth;
  final void Function(String id) onMoveStart;
  final void Function(double dx, double dy) onMoveUpdate;
  final void Function(String id, double scale) onMoveEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(annotationToolProvider);
    final a = annotation;
    // On touch, only the selected annotation can be dragged: otherwise a scroll
    // that happens to start on one would move it by accident.
    final canDrag = tool == AnnotationTool.select &&
        (isSelected || !isTouchPlatform);

    final Widget visual = switch (a) {
      TextAnnotation(:final fontFamily, :final fontSize, :final colorArgb, :final text) =>
        _TextAnnotationVisual(
          text: text,
          fontFamily: fontFamily,
          fontSize: fontSize,
          scale: scale,
          colorArgb: colorArgb,
          isSelected: isSelected,
          autoSize: autoSizeText,
          maxWidth: maxTextWidth,
        ),
      RectAnnotation(:final colorArgb, :final opacity) => _RectAnnotationVisual(
          colorArgb: colorArgb,
          opacity: opacity,
          isSelected: isSelected,
        ),
      StrokeAnnotation(:final points, :final colorArgb, :final strokeWidth, :final rect) =>
        CustomPaint(
          painter: StrokePainter(
            points: points,
            offsetX: rect.x,
            offsetY: rect.y,
            scale: scale,
            colorArgb: colorArgb,
            strokeWidth: strokeWidth,
          ),
          child: isSelected
              ? Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.indigoAccent, width: 1.5),
                  ),
                )
              : const SizedBox.expand(),
        ),
      HighlightAnnotation(:final colorArgb, :final opacity) => _RectAnnotationVisual(
          colorArgb: colorArgb,
          opacity: opacity,
          isSelected: isSelected,
        ),
      ImageAnnotation() => _ImageAnnotationVisual(
          annotation: a,
          isSelected: isSelected,
        ),
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        ref.read(annotationToolProvider.notifier).set(AnnotationTool.select);
        ref.read(selectedAnnotationProvider.notifier).set(a.id);
      },
      onDoubleTap: a is! TextAnnotation
          ? null
          : () => editTextAnnotation(context, ref, a),
      onPanStart: canDrag ? (_) => onMoveStart(a.id) : null,
      onPanUpdate: canDrag ? (d) => onMoveUpdate(d.delta.dx, d.delta.dy) : null,
      onPanEnd: canDrag ? (_) => onMoveEnd(a.id, scale) : null,
      child: MouseRegion(
        cursor: canDrag ? SystemMouseCursors.move : MouseCursor.defer,
        child: visual,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Visual widgets
// ---------------------------------------------------------------------------

class _TextAnnotationVisual extends StatelessWidget {
  const _TextAnnotationVisual({
    required this.text,
    required this.fontFamily,
    required this.fontSize,
    required this.scale,
    required this.colorArgb,
    required this.isSelected,
    required this.autoSize,
    required this.maxWidth,
  });

  final String text;
  final String fontFamily;
  final double fontSize;
  final double scale;
  final int colorArgb;
  final bool isSelected;
  /// When true the widget shrink-wraps to fit the text, up to [maxWidth].
  /// When false the parent Positioned constrains the width and text wraps within it.
  final bool autoSize;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      // Foreground: a background border would add padding and shift the text
      // every time the annotation is selected.
      foregroundDecoration: BoxDecoration(
        border: isSelected
            ? Border.all(color: Colors.indigoAccent, width: 1.5)
            : null,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: kTextPaddingX * scale,
        vertical: kTextPaddingY * scale,
      ),
      child: Text(
        text,
        softWrap: true,
        // The system font scale must not change what gets exported.
        textScaler: TextScaler.noScaling,
        style: annotationTextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize * scale,
          colorArgb: colorArgb,
        ),
      ),
    );
    if (autoSize) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: IntrinsicWidth(child: IntrinsicHeight(child: inner)),
      );
    }
    // Fixed box (after resize): clip overflowing text to the box bounds.
    return ClipRect(child: inner);
  }
}

class _RectAnnotationVisual extends StatelessWidget {
  const _RectAnnotationVisual({
    required this.colorArgb,
    required this.opacity,
    required this.isSelected,
  });

  final int colorArgb;
  final double opacity;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Color(colorArgb).withValues(alpha: opacity),
        border: isSelected
            ? Border.all(color: Colors.indigoAccent, width: 1.5)
            : null,
      ),
    );
  }
}

class _ImageAnnotationVisual extends StatefulWidget {
  const _ImageAnnotationVisual({
    required this.annotation,
    required this.isSelected,
  });

  final ImageAnnotation annotation;
  final bool isSelected;

  @override
  State<_ImageAnnotationVisual> createState() => _ImageAnnotationVisualState();
}

class _ImageAnnotationVisualState extends State<_ImageAnnotationVisual> {
  // Kept between builds: new bytes on every frame of a drag would decode the
  // picture again each time.
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ImageAnnotationVisual old) {
    super.didUpdateWidget(old);
    final a = widget.annotation;
    if (old.annotation.pngBase64 != a.pngBase64 ||
        old.annotation.removeBackground != a.removeBackground) {
      _load();
    }
  }

  Future<void> _load() async {
    final a = widget.annotation;
    final original = base64Decode(a.pngBase64);
    if (!a.removeBackground) {
      _bytes = original;
      return;
    }
    // Until it is ready, whatever was on screen stays.
    final ink = await removeBackground(original);
    if (!mounted ||
        !widget.annotation.removeBackground ||
        widget.annotation.pngBase64 != a.pngBase64) {
      return;
    }
    setState(() => _bytes = ink);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      foregroundDecoration: BoxDecoration(
        border: widget.isSelected
            ? Border.all(color: Colors.indigoAccent, width: 1.5)
            : null,
      ),
      child: _bytes == null
          ? const SizedBox.expand()
          : Image.memory(
              _bytes!,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              opacity: AlwaysStoppedAnimation(widget.annotation.opacity),
            ),
    );
  }
}
