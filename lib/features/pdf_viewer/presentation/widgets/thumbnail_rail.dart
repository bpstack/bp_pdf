import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/pdf_session_provider.dart';
import '../providers/thumbnail_provider.dart';
import '../providers/viewer_controller_provider.dart';
import '../providers/viewer_state_providers.dart';

/// Left sidebar with one thumbnail per page of the open document.
///
/// Tapping a thumbnail tells the viewer to jump to that page. Each
/// thumbnail is rendered on demand by the [thumbnailProvider] family. The rail
/// scrolls by itself to keep the current page in sight.
class ThumbnailRail extends ConsumerStatefulWidget {
  const ThumbnailRail({super.key, this.width = 120});

  final double width;

  @override
  ConsumerState<ThumbnailRail> createState() => _ThumbnailRailState();
}

class _ThumbnailRailState extends ConsumerState<ThumbnailRail> {
  static const double _padding = 8;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // Widening the window brings the rail back in the middle of a document.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final session = ref.read(pdfSessionProvider);
    final page = ref.read(currentPageProvider);
    if (session == null || page < 1) return;
    final position = _scroll.position;
    if (position.maxScrollExtent <= 0) return; // all of them are visible
    // Every tile is as tall as the prototype.
    final tile = (position.maxScrollExtent +
            position.viewportDimension -
            2 * _padding) /
        session.pageCount;
    final top = _padding + (page - 1) * tile;
    if (top >= position.pixels &&
        top + tile <= position.pixels + position.viewportDimension) {
      return;
    }
    final target = (top - (position.viewportDimension - tile) / 2)
        .clamp(0.0, position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    ref.listen(currentPageProvider, (_, _) => _reveal());
    final session = ref.watch(pdfSessionProvider);
    if (session == null) return const SizedBox.shrink();

    final current = ref.watch(currentPageProvider);

    return Container(
      width: width,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: _padding),
        itemCount: session.pageCount,
        prototypeItem: _ThumbnailTile(
          pageNumber: 1,
          isActive: false,
          width: width,
          onTap: () {},
        ),
        itemBuilder: (context, i) {
          final pageNumber = i + 1;
          final isActive = pageNumber == current;
          return _ThumbnailTile(
            pageNumber: pageNumber,
            isActive: isActive,
            width: width,
            onTap: () {
              final c = ref.read(viewerControllerProvider);
              c?.goToPage(pageNumber: pageNumber);
            },
          );
        },
      ),
    );
  }
}

class _ThumbnailTile extends ConsumerWidget {
  const _ThumbnailTile({
    required this.pageNumber,
    required this.isActive,
    required this.width,
    required this.onTap,
  });

  final int pageNumber;
  final bool isActive;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(thumbnailProvider(pageNumber));
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      child: Material(
        color: isActive ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              children: [
                AspectRatio(
                  aspectRatio: 0.75,
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: bytes.when(
                      data: (png) => png == null
                          ? const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(4),
                              child: Image.memory(png, fit: BoxFit.contain),
                            ),
                      loading: () => const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      error: (_, _) => const Icon(Icons.broken_image, size: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$pageNumber',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
