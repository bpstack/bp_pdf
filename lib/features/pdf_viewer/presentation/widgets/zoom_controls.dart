import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../providers/viewer_controller_provider.dart';
import '../providers/viewer_state_providers.dart';

/// Zoom controls driven by pdfrx's REAL absolute scale.
///
/// Both the displayed percentage and the +/- targets are derived from
/// `controller.currentZoom` (the actual on-screen scale), so the number can
/// never desync from the image. 100% == actual size (see [actualSizeZoom]). It is
/// editable: type a value and press Enter to jump to it. The "fit" button snaps
/// to fit-to-page.
class ZoomControls extends ConsumerWidget {
  const ZoomControls({super.key, this.showPercent = true});

  /// Phones have no room for the percentage, and pinch to zoom anyway.
  final bool showPercent;

  /// pdfrx zoom at which the page has its real size. pdfrx's own 1.0 draws one
  /// PDF point (1/72 inch) per logical pixel, but a logical pixel is 1/96 inch
  /// on desktop and 1/160 on Android, so 1.0 looks far too small.
  static double get actualSizeZoom => switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => 160 / 72,
        _ => 96 / 72,
      };

  static int toPercent(double zoom) => (zoom / actualSizeZoom * 100).round();
  static double fromPercent(double percent) => percent / 100 * actualSizeZoom;

  static const double step = 1.25;
  static const double minZoom = 0.1;
  static const double maxZoom = 10.0;

  static Future<void> zoomTo(PdfViewerController controller, double target) {
    final clamped = target.clamp(minZoom, maxZoom);
    // Instant (no animation): rapid clicks must not queue 200ms tweens.
    return controller.setZoom(
      controller.centerPosition,
      clamped,
      duration: Duration.zero,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(viewerControllerProvider);
    final zoom = ref.watch(currentZoomProvider);
    final page = ref.watch(currentPageProvider);
    final ready = controller != null && zoom > 0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Reducir',
          icon: const Icon(Icons.zoom_out),
          onPressed: !ready
              ? null
              : () => zoomTo(controller, controller.currentZoom / step),
        ),
        if (showPercent) ...const [
          SizedBox(width: 4),
          _ZoomPercentField(),
          SizedBox(width: 4),
        ],
        IconButton(
          tooltip: 'Aumentar',
          icon: const Icon(Icons.zoom_in),
          onPressed: !ready
              ? null
              : () => zoomTo(controller, controller.currentZoom * step),
        ),
        IconButton(
          tooltip: 'Ajustar a la página',
          icon: const Icon(Icons.fit_screen),
          onPressed: !ready
              ? null
              : () => controller.goTo(
                  controller.calcMatrixForFit(pageNumber: page < 1 ? 1 : page),
                  duration: Duration.zero,
                ),
        ),
      ],
    );
  }
}

/// Editable zoom percentage. Shows the live scale; typing a number and
/// submitting jumps to that zoom. While focused it does not auto-overwrite what
/// the user is typing.
class _ZoomPercentField extends ConsumerStatefulWidget {
  const _ZoomPercentField();

  @override
  ConsumerState<_ZoomPercentField> createState() => _ZoomPercentFieldState();
}

class _ZoomPercentFieldState extends ConsumerState<_ZoomPercentField> {
  final _controllerText = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      // On losing focus without submitting, resync to the real value.
      if (!_focus.hasFocus) _syncToLive();
    });
  }

  @override
  void dispose() {
    _controllerText.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _syncToLive() {
    final zoom = ref.read(currentZoomProvider);
    _controllerText.text = zoom > 0 ? '${ZoomControls.toPercent(zoom)}' : '';
  }

  void _submit(String raw) {
    final viewer = ref.read(viewerControllerProvider);
    if (viewer == null) return;
    final value = double.tryParse(raw.replaceAll(',', '.'));
    if (value == null || value <= 0) {
      _syncToLive();
      return;
    }
    ZoomControls.zoomTo(viewer, ZoomControls.fromPercent(value));
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final zoom = ref.watch(currentZoomProvider);
    final ready = ref.watch(viewerControllerProvider) != null && zoom > 0;

    // Keep the field in sync with the live scale unless the user is editing.
    if (!_focus.hasFocus) {
      final text = ready ? '${ZoomControls.toPercent(zoom)}' : '';
      if (_controllerText.text != text) {
        _controllerText.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    }

    return SizedBox(
      width: 64,
      child: TextField(
        controller: _controllerText,
        focusNode: _focus,
        enabled: ready,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        style: Theme.of(context).textTheme.bodySmall,
        decoration: const InputDecoration(
          isDense: true,
          suffixText: '%',
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          border: OutlineInputBorder(),
        ),
        onSubmitted: _submit,
        onTapOutside: (_) => _focus.unfocus(),
      ),
    );
  }
}
