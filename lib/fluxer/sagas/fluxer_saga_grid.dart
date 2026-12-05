// FluxerPlayer: Rejilla de las películas de una saga (pestaña «Saga» de las
// fichas moderna y frost; en los demás estilos, el botón «Saga» abre
// [FluxerSagaPage]) y, debajo, las demás sagas de la película, una fila cada
// una ([FluxerOtherSagas]). Las que no puede ver salen en blanco y negro, con
// lo que les pasa, y abren su ventana (con «Pedir película» si falta).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/scroll_edge_arrows.dart';
import '../fluxer_strings.dart';
import 'fluxer_sagas.dart';

class FluxerSagaGrid extends StatefulWidget {
  const FluxerSagaGrid({super.key, required this.saga, this.beforeOpen});

  final FluxerSaga saga;

  /// Antes de abrir una película (la página de la saga se cierra).
  final VoidCallback? beforeOpen;

  @override
  State<FluxerSagaGrid> createState() => _FluxerSagaGridState();
}

class _FluxerSagaGridState extends State<FluxerSagaGrid> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final columns = (constraints.maxWidth / 130).floor().clamp(3, 8);
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FluxerSagaTitle(saga: widget.saga),
            const SizedBox(height: 10),
            Wrap(
              spacing: gap,
              runSpacing: 16,
              children: [
                for (final part in widget.saga.parts)
                  FluxerSagaPartCard(
                    saga: widget.saga,
                    part: part,
                    width: width,
                    beforeOpen: widget.beforeOpen,
                    onChanged: () => setState(() {}),
                  ),
              ],
            ),
            FluxerOtherSagas(saga: widget.saga, cardWidth: width, beforeOpen: widget.beforeOpen),
          ],
        );
      },
    );
  }
}

/// Las demás sagas de la película, debajo de la principal: una fila cada
/// una, con desplazamiento lateral.
class FluxerOtherSagas extends StatefulWidget {
  const FluxerOtherSagas({super.key, required this.saga, this.cardWidth = 130, this.beforeOpen});

  final FluxerSaga saga;
  final double cardWidth;
  final VoidCallback? beforeOpen;

  @override
  State<FluxerOtherSagas> createState() => _FluxerOtherSagasState();
}

class _FluxerOtherSagasState extends State<FluxerOtherSagas> {
  /// Una por saga, para las flechas del ordenador.
  final _scrolls = <int, ScrollController>{};

  @override
  void dispose() {
    for (final controller in _scrolls.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final others = widget.saga.others;
    if (others.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final saga in others) ...[
          const SizedBox(height: 28),
          FluxerSagaTitle(saga: saga),
          const SizedBox(height: 10),
          // Con ratón, flechas a los lados (la rueda solo mueve arriba y abajo).
          ScrollEdgeArrows(
            controller: _scrolls.putIfAbsent(saga.id, ScrollController.new),
            child: SingleChildScrollView(
              controller: _scrolls[saga.id],
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final part in saga.parts)
                    FluxerSagaPartCard(
                      saga: saga,
                      part: part,
                      width: widget.cardWidth,
                      beforeOpen: widget.beforeOpen,
                      onChanged: () => setState(() {}),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// El título de una saga sobre sus películas: «trilogía de Iron Man · 1 de 3».
class FluxerSagaTitle extends StatelessWidget {
  const FluxerSagaTitle({super.key, required this.saga});

  final FluxerSaga saga;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Text(
      saga.position == null ? saga.name : s.sagaLine(saga.name, saga.position!, saga.total),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

/// Una película de una saga: póster (en blanco y negro si no la puede ver),
/// título y lo que le pasa.
class FluxerSagaPartCard extends StatelessWidget {
  const FluxerSagaPartCard({
    super.key,
    required this.saga,
    required this.part,
    required this.width,
    this.beforeOpen,
    this.onChanged,
  });

  final FluxerSaga saga;
  final FluxerSagaPart part;
  final double width;
  final VoidCallback? beforeOpen;

  /// Tras pedirla (cambia lo que pone debajo).
  final VoidCallback? onChanged;

  Future<void> _open(BuildContext context) async {
    final item = part.item;
    if (part.available && item != null) {
      if (part.current) return;
      final router = GoRouter.of(context);
      beforeOpen?.call();
      router.push(Destinations.item(item.id, serverId: item.serverId));
      return;
    }
    if (await showFluxerSagaPartDialog(context, saga, part)) onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final theme = Theme.of(context);
    final note = part.note(s);
    return SizedBox(
      width: width,
      // Sin un Material encima, el InkWell no responde al ratón (ni pone la mano).
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
        borderRadius: BorderRadius.circular(12),
        mouseCursor: SystemMouseCursors.click,
        onTap: () => _open(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: note == null ? 1 : 0.6,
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
                        : ColorFiltered(
                            // Las que no puede ver, en blanco y negro.
                            colorFilter: note == null ? _noFilter : _grayscale,
                            child: OfflineAwareImage(
                              imageUrl: part.poster!,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => const SizedBox.shrink(),
                            ),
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
            if (note != null)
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
    );
  }
}

/// La saga a pantalla completa, para los estilos de ficha sin pestaña «Saga».
class FluxerSagaPage extends StatelessWidget {
  const FluxerSagaPage({super.key, required this.saga});

  final FluxerSaga saga;

  static Future<void> open(BuildContext context, FluxerSaga saga) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FluxerSagaPage(saga: saga)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(saga.movieTitle == null ? saga.name : FluxerStrings.of(context).sagasOf(saga.movieTitle!))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (saga.overview case final overview? when overview.isNotEmpty) ...[
                Text(overview, style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
                const SizedBox(height: 20),
              ],
              FluxerSagaGrid(saga: saga, beforeOpen: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }
}

const _noFilter = ColorFilter.mode(Colors.transparent, BlendMode.dst);

const _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);
