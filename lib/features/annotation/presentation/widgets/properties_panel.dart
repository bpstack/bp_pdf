import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/platform.dart';
import '../../../../services/font_registry/font_registry.dart';
import '../../domain/entities/annotation.dart';
import '../providers/annotation_providers.dart';
import 'annotation_layer.dart';

// ---------------------------------------------------------------------------
// Public entry point
// ---------------------------------------------------------------------------

/// Right-side contextual properties panel.
///
/// Shows editable defaults for the active annotation tool, or live-editable
/// properties for the currently-selected annotation. Hides itself when there
/// is nothing relevant to display.
class PropertiesPanel extends ConsumerWidget {
  const PropertiesPanel({super.key, this.fillWidth = false});

  /// When true the panel fills its parent instead of using a fixed 200 dp width.
  /// Use this inside a modal bottom sheet.
  final bool fillWidth;

  static const double _kWidth = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(annotationToolProvider);
    final selectedId = ref.watch(selectedAnnotationProvider);

    final selected = tool != AnnotationTool.select || selectedId == null
        ? null
        : ref
            .watch(annotationsProvider)
            .where((a) => a.id == selectedId)
            .firstOrNull;

    final (String, Widget)? content = switch (tool) {
      AnnotationTool.addText => ('Estilo de texto', const _TextDefaults()),
      AnnotationTool.addRect => ('Tapar', _BoxDefaults(rectStyleProvider)),
      AnnotationTool.addHighlight => (
          'Resaltado',
          _BoxDefaults(highlightStyleProvider),
        ),
      AnnotationTool.addStroke => ('Trazo', const _StrokeDefaults()),
      AnnotationTool.addImage => null,
      AnnotationTool.select => selected == null
          ? null
          : (
              _titleForAnnotation(selected),
              _SelectedAnnotationProps(annotation: selected),
            ),
    };
    if (content == null) return const SizedBox.shrink();
    final (title, body) = content;

    final scheme = Theme.of(context).colorScheme;
    final inner = Container(
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
            ),
          ),
          const Divider(height: 1),
          Padding(padding: const EdgeInsets.all(10), child: body),
        ],
      ),
    );
    return fillWidth ? inner : SizedBox(width: _kWidth, child: inner);
  }

  static String _titleForAnnotation(Annotation a) => switch (a) {
        TextAnnotation() => 'Texto',
        RectAnnotation() => 'Tapar',
        HighlightAnnotation() => 'Resaltado',
        StrokeAnnotation() => 'Trazo',
        ImageAnnotation() => 'Imagen',
      };
}

// ---------------------------------------------------------------------------
// Tool defaults
// ---------------------------------------------------------------------------

class _TextDefaults extends ConsumerWidget {
  const _TextDefaults();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(textStyleProvider);
    final n = ref.read(textStyleProvider.notifier);
    return _PropsColumn(children: [
      _FontFamilyRow(
        current: s.fontFamily,
        onChange: n.setFontFamily,
      ),
      _FontSizeRow(
        current: s.fontSize,
        onChange: n.setFontSize,
      ),
      _ColorRow(argb: s.colorArgb, onChange: n.setColor),
    ]);
  }
}

/// Cover and highlight share the same properties.
class _BoxDefaults extends ConsumerWidget {
  const _BoxDefaults(this.provider);
  final NotifierProvider<BoxStyleNotifier, BoxStyleSpec> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(provider);
    final n = ref.read(provider.notifier);
    return _PropsColumn(children: [
      _ColorRow(argb: s.colorArgb, onChange: n.setColor),
      _OpacityRow(value: s.opacity, onChange: n.setOpacity),
    ]);
  }
}

class _StrokeDefaults extends ConsumerWidget {
  const _StrokeDefaults();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(strokeStyleProvider);
    final n = ref.read(strokeStyleProvider.notifier);
    return _PropsColumn(children: [
      _ColorRow(argb: s.colorArgb, onChange: n.setColor),
      _StrokeWidthRow(value: s.strokeWidth, onChange: n.setWidth),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Selected annotation (live edit)
// ---------------------------------------------------------------------------

class _SelectedAnnotationProps extends ConsumerWidget {
  const _SelectedAnnotationProps({required this.annotation});
  final Annotation annotation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.read(annotationsProvider.notifier).updateLocal;

    return _PropsColumn(
      children: switch (annotation) {
        final TextAnnotation a => [
            _FontFamilyRow(
              current: a.fontFamily,
              onChange: (v) => update(a.copyWith(fontFamily: v)),
            ),
            _FontSizeRow(
              current: a.fontSize,
              onChange: (v) => update(a.copyWith(fontSize: v)),
            ),
            _ColorRow(
              argb: a.colorArgb,
              onChange: (v) => update(a.copyWith(colorArgb: v)),
            ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => editTextAnnotation(context, ref, a),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar texto'),
              ),
            ),
          ],
        final RectAnnotation a => [
            _ColorRow(
              argb: a.colorArgb,
              onChange: (v) => update(a.copyWith(colorArgb: v)),
            ),
            _OpacityRow(
              value: a.opacity,
              onChange: (v) => update(a.copyWith(opacity: v)),
            ),
          ],
        final HighlightAnnotation a => [
            _ColorRow(
              argb: a.colorArgb,
              onChange: (v) => update(a.copyWith(colorArgb: v)),
            ),
            _OpacityRow(
              value: a.opacity,
              onChange: (v) => update(a.copyWith(opacity: v)),
            ),
          ],
        final StrokeAnnotation a => [
            _ColorRow(
              argb: a.colorArgb,
              onChange: (v) => update(a.copyWith(colorArgb: v)),
            ),
            _StrokeWidthRow(
              value: a.strokeWidth,
              onChange: (v) => update(a.copyWith(strokeWidth: v)),
            ),
          ],
        final ImageAnnotation a => [
            _SwitchRow(
              label: 'Quitar fondo blanco',
              value: a.removeBackground,
              onChange: (v) => update(a.copyWith(removeBackground: v)),
            ),
            _OpacityRow(
              value: a.opacity,
              onChange: (v) => update(a.copyWith(opacity: v)),
            ),
          ],
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Reusable control widgets
// ---------------------------------------------------------------------------

class _PropsColumn extends StatelessWidget {
  const _PropsColumn({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children
          .expand((w) => [w, const SizedBox(height: 12)])
          .toList()
        ..removeLast(),
    );
  }
}

// Few on purpose: every colour is one tap away, with its name for tooltips and
// screen readers.
const Map<int, String> _kPalette = {
  0xFF000000: 'Negro',
  0xFF757575: 'Gris',
  0xFFFFFFFF: 'Blanco',
  0xFFE53935: 'Rojo',
  0xFFFB8C00: 'Naranja',
  0xFFFFFF00: 'Amarillo',
  0xFF43A047: 'Verde',
  0xFF1E88E5: 'Azul',
  0xFF5E35B1: 'Morado',
  0xFFD81B60: 'Rosa',
};

/// Labelled palette; the current colour is ticked.
class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.argb, required this.onChange});

  final int argb;
  final void Function(int argb) onChange;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Finger-sized in the phone's sheet; five per row in the desktop panel.
    final size = isMobilePlatform ? 40.0 : 30.0;
    final colors = {
      ..._kPalette,
      // Projects saved with other colours still show theirs.
      if (!_kPalette.containsKey(argb)) argb: 'Color actual',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Color', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final MapEntry(key: c, value: name) in colors.entries)
              Tooltip(
                message: name,
                child: Semantics(
                  button: true,
                  selected: c == argb,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: c == argb ? null : () => onChange(c),
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(c),
                        border: Border.all(
                          color: c == argb ? scheme.primary : scheme.outline,
                          width: c == argb ? 3 : 1,
                        ),
                      ),
                      child: c != argb
                          ? null
                          : Icon(
                              Icons.check,
                              size: size / 2,
                              color: Color(c).computeLuminance() > 0.4
                                  ? Colors.black
                                  : Colors.white,
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChange,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChange(!value),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
            Switch(
              value: value,
              onChanged: onChange,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ),
      ),
    );
  }
}

class _OpacityRow extends StatelessWidget {
  const _OpacityRow({required this.value, required this.onChange});
  final double value;
  final ValueChanged<double> onChange;

  @override
  Widget build(BuildContext context) => _SliderRow(
        label: 'Opacidad',
        value: value,
        min: 0.05,
        max: 1.0,
        displayPercent: true,
        onChange: onChange,
      );
}

class _StrokeWidthRow extends StatelessWidget {
  const _StrokeWidthRow({required this.value, required this.onChange});
  final double value;
  final ValueChanged<double> onChange;

  @override
  Widget build(BuildContext context) => _SliderRow(
        label: 'Grosor',
        value: value,
        min: 1.0,
        max: 12.0,
        onChange: onChange,
      );
}

/// Labelled slider. [displayPercent] formats value as 0–100%.
class _SliderRow extends StatefulWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChange,
    this.displayPercent = false,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool displayPercent;
  final void Function(double) onChange;

  @override
  State<_SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<_SliderRow> {
  late double _local;

  @override
  void initState() {
    super.initState();
    _local = widget.value;
  }

  @override
  void didUpdateWidget(_SliderRow old) {
    super.didUpdateWidget(old);
    // Sync from provider if changed externally (e.g. undo)
    if ((old.value - widget.value).abs() > 0.001) {
      _local = widget.value;
    }
  }

  String get _display => widget.displayPercent
      ? '${(_local * 100).round()}%'
      : _local.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(widget.label,
                  style: Theme.of(context).textTheme.bodySmall),
            ),
            Text(_display,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    )),
          ],
        ),
        Slider(
          value: _local,
          min: widget.min,
          max: widget.max,
          onChanged: (v) => setState(() => _local = v),
          onChangeEnd: widget.onChange, // commit + undo snapshot on release
        ),
      ],
    );
  }
}

/// Dropdown for font family.
class _FontFamilyRow extends StatelessWidget {
  const _FontFamilyRow({
    required this.current,
    required this.onChange,
  });

  final String current;
  final void Function(String) onChange;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Fuente', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        DropdownButton<String>(
          value: current,
          isExpanded: true,
          isDense: true,
          onChanged: (v) {
            if (v != null) onChange(v);
          },
          items: FontRegistry.curado
              .map(
                (f) => DropdownMenuItem<String>(
                  value: f.family,
                  child: Text(f.family,
                      style: TextStyle(fontFamily: f.family, fontSize: 13)),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

/// Number field for font size.
class _FontSizeRow extends StatefulWidget {
  const _FontSizeRow({required this.current, required this.onChange});
  final double current;
  final void Function(double) onChange;

  @override
  State<_FontSizeRow> createState() => _FontSizeRowState();
}

class _FontSizeRowState extends State<_FontSizeRow> {
  static const double _min = 1;
  static const double _max = 500;

  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _format(widget.current));
  }

  @override
  void didUpdateWidget(_FontSizeRow old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      final t = _format(widget.current);
      if (_ctrl.text != t) _ctrl.text = t;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static String _format(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  void _commit() {
    final v = double.tryParse(_ctrl.text.replaceAll(',', '.'));
    final size = v == null || v <= 0 ? widget.current : v.clamp(_min, _max);
    _ctrl.text = _format(size);
    // Unchanged values must not reach the store: each update is an undo step.
    if (size != widget.current) widget.onChange(size);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text('Tamaño',
              style: Theme.of(context).textTheme.bodySmall),
        ),
        SizedBox(
          width: 54,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (!focused) _commit();
            },
            child: TextField(
              controller: _ctrl,
              textAlign: TextAlign.center,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: Theme.of(context).textTheme.bodySmall,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                border: OutlineInputBorder(),
                suffix: Text('pt'),
              ),
              // Enter and clicking elsewhere both unfocus, which commits.
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
            ),
          ),
        ),
      ],
    );
  }
}
