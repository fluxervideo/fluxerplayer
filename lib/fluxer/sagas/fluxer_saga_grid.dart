// FluxerPlayer: Rejilla de las películas de una saga (pestaña «Saga» de las
// fichas moderna y frost; en los demás estilos, el botón «Saga» abre
// [FluxerSagaPage]). Las que no puede ver salen atenuadas, con lo que les
// pasa, y abren su ventana (con «Pedir película» si falta).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/offline_aware_image.dart';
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
  Future<void> _open(FluxerSagaPart part) async {
    final item = part.item;
    if (part.available && item != null) {
      if (part.current) return;
      final router = GoRouter.of(context);
      widget.beforeOpen?.call();
      router.push(Destinations.item(item.id, serverId: item.serverId));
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
                        opacity: part.note(s) == null ? 1 : 0.6,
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
                                      colorFilter: part.note(s) == null ? _noFilter : _grayscale,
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
      appBar: AppBar(title: Text(saga.name)),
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
