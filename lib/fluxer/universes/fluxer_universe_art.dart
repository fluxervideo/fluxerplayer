// FluxerPlayer: piezas de «Universos»: el logo (o el nombre), lo que lleva
// visto y las imágenes de sus títulos.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../ui/widgets/bounded_network_image.dart';
import 'fluxer_universes.dart';

/// La letra de los nombres.
const fluxerUniverseFont = 'Literata';

/// Lo escrito sobre una imagen oscurecida: vale en cualquier tema.
const fluxerUniverseInk = Colors.white;
const _shadow = [Shadow(color: Color(0xB3000000), blurRadius: 12, offset: Offset(0, 2))];

MediaServerClient _clientOf(AggregatedItem item) =>
    GetIt.instance<MediaServerClientFactory>().getClientIfExists(item.serverId) ?? GetIt.instance<MediaServerClient>();

/// El póster de un título, en su servidor.
String? fluxerUniversePoster(AggregatedItem item, int maxWidth) {
  final tag = item.primaryImageTag;
  return tag == null ? null : _clientOf(item).imageApi.getPrimaryImageUrl(item.id, maxWidth: maxWidth, tag: tag);
}

/// El fondo del primero que tenga: lo que sale donde el Hub no tiene imagen.
String? fluxerUniverseBackdrop(Iterable<AggregatedItem> items, int maxWidth) {
  for (final item in items) {
    if (item.backdropImageTags.isNotEmpty) {
      return _clientOf(item).imageApi.getBackdropImageUrl(item.id, maxWidth: maxWidth, tag: item.backdropImageTags.first);
    }
  }
  return null;
}

/// El logo; sin él, o si no carga, el nombre escrito.
class FluxerUniverseLogo extends StatelessWidget {
  const FluxerUniverseLogo({super.key, required this.universe, required this.height, required this.width, required this.fontSize, this.color = fluxerUniverseInk});

  final Color color;
  final FluxerUniverse universe;
  final double height;
  final double width;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final name = Align(
      alignment: Alignment.bottomLeft,
      child: Text(
        universe.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: fluxerUniverseFont,
          fontSize: fontSize,
          height: 1.1,
          fontWeight: FontWeight.w600,
          color: color,
          shadows: color == fluxerUniverseInk ? _shadow : null,
        ),
      ),
    );
    return SizedBox(
      width: width,
      height: height,
      child: Semantics(
        label: universe.name,
        image: universe.logo != null,
        excludeSemantics: true,
        child: switch (universe.logo) {
          final logo? => BoundedNetworkImage(
              imageUrl: logo,
              fit: BoxFit.contain,
              alignment: Alignment.bottomLeft,
              minWidth: 300,
              maxWidth: 800,
              errorBuilder: (_, _, _) => name,
            ),
          null => name,
        },
      ),
    );
  }
}

/// La barra de lo visto.
class FluxerUniverseBar extends StatelessWidget {
  const FluxerUniverseBar({super.key, required this.titles, required this.width, required this.height});

  final FluxerUniverseTitles titles;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: LinearProgressIndicator(
            value: titles.all.isEmpty ? 0 : titles.watched / titles.all.length,
            minHeight: height,
            color: AppColorScheme.accent,
            backgroundColor: fluxerUniverseInk.withValues(alpha: 0.22),
          ),
        ),
      );
}

/// Una imagen que llena su hueco; sin ella, un color del tema.
class FluxerUniverseImage extends StatelessWidget {
  const FluxerUniverseImage({super.key, required this.url, this.maxWidth = 1280, this.alignment = const Alignment(0, -0.3)});

  final String? url;
  final int maxWidth;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final plain = ColoredBox(color: Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.28), const Color(0xFF0B0F1C)));
    return switch (url) {
      final url? => BoundedNetworkImage(
          key: ValueKey(url),
          imageUrl: url,
          alignment: alignment,
          minWidth: 480,
          maxWidth: maxWidth,
          sourceAspectRatio: 16 / 9,
          errorBuilder: (_, _, _) => plain,
        ),
      null => plain,
    };
  }
}
