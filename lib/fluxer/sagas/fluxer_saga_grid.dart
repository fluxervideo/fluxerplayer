// FluxerPlayer: Rejilla de las películas de una saga (pestaña «Saga» de la
// ficha moderna, la del móvil). Las que no puede ver salen atenuadas, con
// lo que les pasa, y abren su ventana (con «Pedir película» si falta).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../fluxer_strings.dart';
import 'fluxer_sagas.dart';

class FluxerSagaGrid extends StatefulWidget {
  const FluxerSagaGrid({super.key, required this.saga});

  final FluxerSaga saga;

  @override
  State<FluxerSagaGrid> createState() => _FluxerSagaGridState();
}

class _FluxerSagaGridState extends State<FluxerSagaGrid> {
  Future<void> _open(FluxerSagaPart part) async {
    final item = part.item;
    if (part.available && item != null) {
      if (!part.current) context.push(Destinations.item(item.id, serverId: item.serverId));
      return;
    }
    if (await showFluxerSagaPartDialog(context, widget.saga, part) && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final columns = (constraints.maxWidth / 130).floor().clamp(3, 8);
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: 16,
          children: [
            for (final part in widget.saga.parts)
              SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _open(part),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Opacity(
                        opacity: part.note(s) == null ? 1 : 0.45,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AspectRatio(
                            aspectRatio: 2 / 3,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                border: part.current ? Border.all(color: theme.colorScheme.primary, width: 2) : null,
                              ),
                              child: part.poster == null
                                  ? const SizedBox.shrink()
                                  : OfflineAwareImage(
                                      imageUrl: part.poster!,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                                    ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        part.year == null ? part.title : '${part.title} (${part.year})',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (part.note(s) case final note?)
                        Text(
                          note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: Colors.white60),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
