import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/viewer_controller_provider.dart';
import '../providers/viewer_state_providers.dart';

/// Compact page navigation: previous, "N / M" (tap it to jump to a page), next. Disabled when no document is open.
class PageNavigationBar extends ConsumerWidget {
  const PageNavigationBar({super.key, required this.totalPages});

  final int totalPages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentPageProvider);
    final controller = ref.watch(viewerControllerProvider);
    final hasDoc = totalPages > 0 && controller != null;
    final canPrev = hasDoc && current > 1;
    final canNext = hasDoc && current < totalPages;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Página anterior',
          icon: const Icon(Icons.chevron_left),
          onPressed: !canPrev ? null : () => controller.goToPage(pageNumber: current - 1),
        ),
        SizedBox(
          width: 90,
          child: Tooltip(
            message: 'Ir a página',
            child: TextButton(
              onPressed:
                  !hasDoc ? null : () => _showJumpDialog(context, ref, totalPages),
              child: Text(
                hasDoc ? '$current / $totalPages' : '— / —',
                maxLines: 1,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Página siguiente',
          icon: const Icon(Icons.chevron_right),
          onPressed: !canNext ? null : () => controller.goToPage(pageNumber: current + 1),
        ),
      ],
    );
  }

  Future<void> _showJumpDialog(BuildContext context, WidgetRef ref, int max) async {
    final page = await showDialog<int>(
      context: context,
      builder: (_) =>
          _JumpDialog(current: ref.read(currentPageProvider), max: max),
    );
    if (page == null || !context.mounted) return;
    await ref.read(viewerControllerProvider)?.goToPage(pageNumber: page);
  }
}

/// Asks for a page number and only returns one that exists.
class _JumpDialog extends StatefulWidget {
  const _JumpDialog({required this.current, required this.max});

  final int current;
  final int max;

  @override
  State<_JumpDialog> createState() => _JumpDialogState();
}

class _JumpDialogState extends State<_JumpDialog> {
  // Selected, so that typing replaces it.
  late final _text = TextEditingController.fromValue(TextEditingValue(
    text: '${widget.current}',
    selection:
        TextSelection(baseOffset: 0, extentOffset: '${widget.current}'.length),
  ));
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final page = int.tryParse(_text.text.trim());
    if (page == null || page < 1 || page > widget.max) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(page);
  }

  @override
  Widget build(BuildContext context) {
    final range = 'De 1 a ${widget.max}';
    return AlertDialog(
      title: const Text('Ir a página'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          helperText: range,
          errorText: _invalid ? 'Escribe un número. $range' : null,
        ),
        // Keeps the focus, and the dialog, when the number is not valid.
        onEditingComplete: _submit,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Ir')),
      ],
    );
  }
}
