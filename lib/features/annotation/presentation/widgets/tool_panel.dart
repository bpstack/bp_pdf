import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../services/image_loader/image_loader.dart';
import '../../../pdf_viewer/presentation/providers/pdf_session_provider.dart';
import '../providers/annotation_providers.dart';

/// Icon toolbar. Vertical (left side) on desktop; horizontal (top) on mobile.
class ToolPanel extends ConsumerWidget {
  const ToolPanel({super.key, this.horizontal = false});

  final bool horizontal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(annotationToolProvider);
    final selectedId = ref.watch(selectedAnnotationProvider);
    final undoRedo = ref.watch(undoRedoProvider);
    final scheme = Theme.of(context).colorScheme;

    // Horizontal buttons share the phone's width, so they cannot insist on the
    // default 48 dp each; the bar's height keeps them easy to hit.
    final buttonStyle = IconButton.styleFrom(
      foregroundColor: scheme.onSurfaceVariant,
      padding: horizontal ? EdgeInsets.zero : null,
      minimumSize: horizontal ? const Size(36, 44) : null,
      tapTargetSize: horizontal ? MaterialTapTargetSize.shrinkWrap : null,
    );

    Widget btn(
      IconData icon,
      String tooltip,
      AnnotationTool t, {
      Color? activeColor,
      VoidCallback? onTap,
      required String label,
    }) {
      final active = tool == t;
      final color =
          active ? (activeColor ?? scheme.primary) : scheme.onSurfaceVariant;
      // Icon + small caption in a single target: no need to guess, hover or
      // aim at the icon.
      return Tooltip(
        message: tooltip,
        preferBelow: !horizontal,
        child: Semantics(
          button: true,
          selected: active,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap ??
                () => ref.read(annotationToolProvider.notifier).toggle(t),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              decoration: BoxDecoration(
                color: active ? scheme.secondaryContainer : null,
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: color),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 11, height: 1, color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget iconAction({
      required IconData icon,
      required String tooltip,
      required VoidCallback? onPressed,
    }) {
      return Tooltip(
        message: tooltip,
        preferBelow: !horizontal,
        child: IconButton(
          icon: Icon(icon, size: 22),
          onPressed: onPressed,
          style: buttonStyle,
        ),
      );
    }

    final items = [
      btn(Icons.pan_tool_alt_outlined, 'Desplazar la página y seleccionar anotaciones',
          AnnotationTool.select,
          label: 'Mover'),

      if (horizontal) _HDivider(scheme) else _VDivider(scheme),

      // Annotation tools
      btn(Icons.title, 'Añadir texto', AnnotationTool.addText,
          label: 'Texto'),
      btn(Icons.rectangle_outlined, 'Tapar contenido (tipp-ex)', AnnotationTool.addRect,
          label: 'Tapar'),
      btn(Icons.brush_outlined, 'Dibujar a mano alzada', AnnotationTool.addStroke,
          label: 'Dibujar'),
      btn(Icons.highlight, 'Resaltar zona', AnnotationTool.addHighlight,
          label: 'Resaltar'),
      btn(Icons.image_outlined, 'Añadir una imagen, por ejemplo una firma',
          AnnotationTool.addImage,
          onTap: () => _chooseImage(context, ref), label: 'Imagen'),

      if (horizontal) _HDivider(scheme) else _VDivider(scheme),

      // History
      iconAction(
        icon: Icons.undo,
        tooltip: 'Deshacer (Ctrl+Z)',
        onPressed: undoRedo.canUndo
            ? () => ref.read(annotationsProvider.notifier).undoAnnotations()
            : null,
      ),
      iconAction(
        icon: Icons.redo,
        tooltip: 'Rehacer (Ctrl+Y)',
        onPressed: undoRedo.canRedo
            ? () => ref.read(annotationsProvider.notifier).redoAnnotations()
            : null,
      ),

      if (horizontal) _HDivider(scheme) else _VDivider(scheme),

      // Actions
      iconAction(
        icon: Icons.delete_outline,
        tooltip: 'Eliminar selección (Supr)',
        onPressed: selectedId == null
            ? null
            : () => ref.read(annotationsProvider.notifier).removeLocal(selectedId),
      ),
    ];

    if (horizontal) {
      return Container(
        height: 64,
        color: scheme.surfaceContainerHighest,
        child: Row(
          children: [
            for (final item in items)
              item is _HDivider ? item : Expanded(child: item),
          ],
        ),
      );
    }

    return Container(
      width: 64,
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      color: scheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [const SizedBox(height: 6), ...items, const SizedBox(height: 6)],
        ),
      ),
    );
  }
}

/// Asks for a picture first; the next tap on the page places it.
Future<void> _chooseImage(BuildContext context, WidgetRef ref) async {
  final tool = ref.read(annotationToolProvider.notifier);
  if (ref.read(annotationToolProvider) == AnnotationTool.addImage) {
    tool.reset();
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final pending = ref.read(pendingImageProvider.notifier);
  final files = ref.read(fileServiceProvider);
  try {
    final bytes = await files.pickImage();
    if (bytes == null) return;
    pending.set(await loadImage(bytes));
    tool.set(AnnotationTool.addImage);
    messenger.showSnackBar(const SnackBar(
      content: Text('Toca la página donde quieras poner la imagen.'),
      duration: Duration(seconds: 3),
    ));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
      content: Text('No se pudo abrir la imagen. Prueba con un PNG o un JPG.'),
    ));
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider(this.scheme);
  final ColorScheme scheme;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, indent: 10, endIndent: 10, color: scheme.outlineVariant),
      );
}

class _HDivider extends StatelessWidget {
  const _HDivider(this.scheme);
  final ColorScheme scheme;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: VerticalDivider(width: 1, indent: 8, endIndent: 8, color: scheme.outlineVariant),
      );
}
